import * as admin from 'firebase-admin';
import * as functions from 'firebase-functions';
import { defineSecret } from 'firebase-functions/params';

admin.initializeApp();
const db = admin.firestore();

const paystackSecretKey = defineSecret('PAYSTACK_SECRET_KEY');
const PAYSTACK_BASE_URL = 'https://api.paystack.co';

const ADMIN_ROLES = new Set([
  'treasurer',
  'vicetreasurer',
  'financialsecretary',
  'president',
  'vicepresident',
  'superadmin',
]);

const FINANCE_ROLES = new Set([
  'treasurer',
  'vicetreasurer',
  'financialsecretary',
  'president',
  'vicepresident',
  'superadmin',
]);

function getNormalizedRoles(userData: admin.firestore.DocumentData): string[] {
  const roles: string[] = [];
  if (typeof userData['role'] === 'string' && userData['role'].trim()) {
    roles.push(userData['role'].trim().toLowerCase());
  }
  if (typeof userData['nationalRole'] === 'string' && userData['nationalRole'].trim()) {
    roles.push(userData['nationalRole'].trim().toLowerCase());
  }
  return roles;
}

function hasAnyRole(userData: admin.firestore.DocumentData, allowed: Set<string>): boolean {
  return getNormalizedRoles(userData).some((r) => allowed.has(r));
}

function isSuperAdminUser(userData: admin.firestore.DocumentData): boolean {
  return getNormalizedRoles(userData).includes('superadmin');
}

async function resolveMemberContext(
  memberId: string
): Promise<{
  memberDocId: string;
  userId: string;
  organizationId: string;
  branchId: string | null;
  memberName: string;
}> {
  const directSnap = await db.collection('members').doc(memberId).get();
  if (directSnap.exists) {
    const d = directSnap.data() || {};
    return {
      memberDocId: directSnap.id,
      userId: (d['userId'] as string) || directSnap.id,
      organizationId: (d['organizationId'] as string) || '',
      branchId: (d['branchId'] as string) || null,
      memberName: (d['fullName'] as string) || 'Member',
    };
  }
  const byUid = await db
    .collection('members')
    .where('userId', '==', memberId)
    .limit(1)
    .get();
  if (!byUid.empty) {
    const doc = byUid.docs[0];
    const d = doc.data() || {};
    return {
      memberDocId: doc.id,
      userId: (d['userId'] as string) || memberId,
      organizationId: (d['organizationId'] as string) || '',
      branchId: (d['branchId'] as string) || null,
      memberName: (d['fullName'] as string) || 'Member',
    };
  }
  return {
    memberDocId: memberId,
    userId: memberId,
    organizationId: '',
    branchId: null,
    memberName: 'Member',
  };
}

function buildBalancedAllocations(
  obligationSnaps: admin.firestore.DocumentSnapshot[],
  totalAmount: number
): {
  allocations: Array<{ obligationId: string; amount: number }>;
  updates: Array<{
    ref: admin.firestore.DocumentReference;
    data: Record<string, unknown>;
  }>;
} {
  let remaining = totalAmount;
  const allocations: Array<{ obligationId: string; amount: number }> = [];
  const updates: Array<{
    ref: admin.firestore.DocumentReference;
    data: Record<string, unknown>;
  }> = [];

  for (const snap of obligationSnaps) {
    if (!snap.exists || remaining <= 0.001) continue;
    const data = snap.data() || {};
    const total = Number(data['amount'] || 0);
    const currentPaid = Number(data['paidAmount'] || 0);
    const currentOutstanding =
      data['outstandingBalance'] !== undefined
        ? Math.max(0, Number(data['outstandingBalance']))
        : Math.max(0, total - currentPaid);
    if (currentOutstanding <= 0.001) continue;

    const allocAmount = Math.min(remaining, currentOutstanding);
    remaining -= allocAmount;
    const newPaid = currentPaid + allocAmount;
    const newOutstanding = Math.max(0, total - newPaid);
    const newStatus =
      newOutstanding <= 0.01 ? 'paid' : newPaid > 0 ? 'partial' : 'unpaid';

    allocations.push({
      obligationId: snap.id,
      amount: allocAmount,
    });
    updates.push({
      ref: snap.ref,
      data: {
        paidAmount: newPaid,
        outstandingBalance: newOutstanding,
        status: newStatus,
        settledAt: newStatus === 'paid' ? admin.firestore.Timestamp.now() : data['settledAt'] || null,
        updatedAt: admin.firestore.Timestamp.now(),
      },
    });
  }

  return { allocations, updates };
}

/**
 * Firestore trigger: when a new levy is created,
 * auto-generate obligation documents for all active members without overwriting existing ones.
 */
export const createObligationsOnLevy = functions.firestore
  .document('levies/{levyId}')
  .onCreate(async (snap, context) => {
    const levyId = context.params.levyId;
    const levy = snap.data();

    const createdAt = admin.firestore.FieldValue.serverTimestamp();

    // Query active members, optionally scoped by organizationId
    let membersQuery: admin.firestore.Query = db
      .collection('members')
      .where('isActive', '==', true);

    if (levy['organizationId']) {
      membersQuery = membersQuery.where('organizationId', '==', levy['organizationId']);
    }

    const membersSnap = await membersQuery.get();

    if (membersSnap.empty) {
      console.log(`No active members found for levy ${levyId}`);
      return;
    }

    const levyScope = ((levy['scope'] as string) || 'branch').toLowerCase();
    const levyBranchId = levy['branchId'] as string | undefined;
    const candidateEntries: Array<{
      ref: admin.firestore.DocumentReference;
      payload: Record<string, unknown>;
    }> = [];

    for (const memberDoc of membersSnap.docs) {
      const memberId = memberDoc.id;
      const memberData = memberDoc.data();
      const userId = memberData['userId'] || memberId;
      const memberBranchId = memberData['branchId'];

      // If levy is branch-scoped, only apply to members belonging to that branch
      if (levyScope === 'branch' && levyBranchId && memberBranchId && levyBranchId !== memberBranchId) {
        continue;
      }

      const obligationRef = db.collection('obligations').doc(`${levyId}_${memberId}`);
      const amount = Number(levy['amountPerMember'] || 0);

      candidateEntries.push({
        ref: obligationRef,
        payload: {
          id: `${levyId}_${memberId}`,
          memberId: memberId,
          userId: userId,
          levyId: levyId,
          scope: levyScope,
          branchId: levyScope === 'national' ? null : (levyBranchId || memberBranchId || null),
          organizationId: levy['organizationId'] || memberData['organizationId'] || '',
          type: levy['type'] || 'specialLevy',
          title: levy['title'] || 'New Levy',
          description: levy['description'] || '',
          amount: amount,
          paidAmount: 0,
          outstandingBalance: amount,
          status: 'unpaid',
          dueDate: levy['dueDate'] || null,
          createdAt: createdAt,
          updatedAt: createdAt,
        },
      });
    }

    if (candidateEntries.length === 0) {
      return;
    }

    // Filter out already-existing obligations and commit in chunks <= 450
    const chunkSize = 450;
    let createdCount = 0;
    for (let i = 0; i < candidateEntries.length; i += chunkSize) {
      const chunk = candidateEntries.slice(i, i + chunkSize);
      const existingSnaps = await db.getAll(...chunk.map((c) => c.ref));
      const batch = db.batch();
      let batchOps = 0;
      for (let j = 0; j < chunk.length; j++) {
        if (!existingSnaps[j].exists) {
          batch.set(chunk[j].ref, chunk[j].payload);
          batchOps++;
          createdCount++;
        }
      }
      if (batchOps > 0) {
        await batch.commit();
      }
    }

    console.log(
      `Created ${createdCount} new obligations for levy ${levyId}`
    );
  });

/**
 * Callable function: create a levy and immediately generate obligations
 * for all active members atomically via chunked batches.
 */
export const createLevyWithObligations = functions.https.onCall(
  async (data, context) => {
    // Verify request is authenticated
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'The function must be called while authenticated.'
      );
    }

    const callerUid = context.auth.uid;

    // Verify caller has treasurer or admin role
    const userDoc = await db.collection('users').doc(callerUid).get();
    if (!userDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'User not found');
    }

    const callerData = userDoc.data() || {};
    if (!hasAnyRole(callerData, ADMIN_ROLES)) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Only treasurers, presidents, or admins can create levies'
      );
    }

    const {
      title,
      description,
      type,
      amountPerMember,
      dueDate,
      targetGroup,
      scope,
      branchId,
      organizationId,
    } = data;

    if (!title || amountPerMember === undefined || amountPerMember === null || !dueDate) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing required fields: title, amountPerMember, dueDate'
      );
    }

    const parsedAmount = Number(amountPerMember);
    if (!Number.isFinite(parsedAmount) || parsedAmount <= 0) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'amountPerMember must be a positive number'
      );
    }

    const parsedDueDate = new Date(dueDate);
    if (Number.isNaN(parsedDueDate.getTime())) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Invalid dueDate'
      );
    }

    const callerOrgId = (callerData['organizationId'] as string) || '';
    const resolvedOrgId = (organizationId as string) || callerOrgId;
    if (!isSuperAdminUser(callerData) && callerOrgId && resolvedOrgId !== callerOrgId) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Cannot create a levy for another organization'
      );
    }

    const resolvedBranchId = branchId || callerData['branchId'] || null;
    const resolvedScope = (scope || 'branch').toLowerCase();

    const timestamp = admin.firestore.FieldValue.serverTimestamp();
    const dueDateTs = admin.firestore.Timestamp.fromDate(parsedDueDate);

    const levyRef = db.collection('levies').doc();

    // Create levy document
    await levyRef.set({
      title,
      description: description || '',
      type: type || 'specialLevy',
      amountPerMember: parsedAmount,
      dueDate: dueDateTs,
      targetGroup: targetGroup || null,
      createdBy: callerUid,
      scope: resolvedScope,
      branchId: resolvedScope === 'national' ? null : resolvedBranchId,
      organizationId: resolvedOrgId,
      isActive: true,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    // Fetch active members scoped by organization
    let memberQuery: admin.firestore.Query = db.collection('members').where('isActive', '==', true);
    if (resolvedOrgId) {
      memberQuery = memberQuery.where('organizationId', '==', resolvedOrgId);
    }
    const membersSnap = await memberQuery.get();

    if (membersSnap.empty) {
      console.log(`No active members found for new levy ${levyRef.id}`);
      return { levyId: levyRef.id, obligationsCreated: 0 };
    }

    // Batch create obligations in chunks of 450 without overwriting existing docs
    const chunkSize = 450;
    const candidates: Array<{
      ref: admin.firestore.DocumentReference;
      payload: Record<string, unknown>;
    }> = [];

    for (const memberDoc of membersSnap.docs) {
      const memberId = memberDoc.id;
      const memberData = memberDoc.data();
      const userId = memberData['userId'] || memberId;
      const memberBranchId = memberData['branchId'];

      // If levy is branch-scoped, skip members belonging to other branches
      if (resolvedScope === 'branch' && resolvedBranchId && memberBranchId && resolvedBranchId !== memberBranchId) {
        continue;
      }

      const obligationRef = db.collection('obligations').doc(`${levyRef.id}_${memberId}`);
      candidates.push({
        ref: obligationRef,
        payload: {
          id: `${levyRef.id}_${memberId}`,
          memberId: memberId,
          userId: userId,
          levyId: levyRef.id,
          scope: resolvedScope,
          branchId: resolvedScope === 'national' ? null : (resolvedBranchId || memberBranchId || null),
          organizationId: resolvedOrgId || memberData['organizationId'] || '',
          type: type || 'specialLevy',
          title: title,
          description: description || '',
          amount: parsedAmount,
          paidAmount: 0,
          outstandingBalance: parsedAmount,
          status: 'unpaid',
          dueDate: dueDateTs,
          createdAt: timestamp,
          updatedAt: timestamp,
        },
      });
    }

    let obligationsCreated = 0;
    for (let i = 0; i < candidates.length; i += chunkSize) {
      const chunk = candidates.slice(i, i + chunkSize);
      const existingSnaps = await db.getAll(...chunk.map((c) => c.ref));
      const batch = db.batch();
      let ops = 0;
      for (let j = 0; j < chunk.length; j++) {
        if (!existingSnaps[j].exists) {
          batch.set(chunk[j].ref, chunk[j].payload);
          ops++;
          obligationsCreated++;
        }
      }
      if (ops > 0) {
        await batch.commit();
      }
    }

    console.log(
      `Created levy ${levyRef.id} with ${obligationsCreated} obligations`
    );
    return { levyId: levyRef.id, obligationsCreated };
  }
);

/**
 * Callable function: initialize a Paystack transaction.
 * Returns an authorization_url for the client to open in a webview.
 */
export const initializePaystackPayment = functions
  .runWith({ secrets: ['PAYSTACK_SECRET_KEY'] })
  .https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Authentication required'
      );
    }

    const { email, amountNaira, reference, metadata } = data;
    const parsedAmountNaira = Number(amountNaira);
    if (!email || !reference || !Number.isFinite(parsedAmountNaira) || parsedAmountNaira <= 0) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing or invalid fields: email, positive amountNaira, reference'
      );
    }

    const secretKey = process.env.PAYSTACK_SECRET_KEY || '';
    if (!secretKey) {
      throw new functions.https.HttpsError(
        'failed-precondition',
        'Paystack secret key not configured'
      );
    }

    try {
      const response = await fetch(`${PAYSTACK_BASE_URL}/transaction/initialize`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${secretKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          email,
          amount: Math.round(parsedAmountNaira * 100), // Paystack uses kobo
          reference,
          metadata: metadata || {},
          callback_url: metadata?.callbackUrl || undefined,
        }),
      });

      const result = (await response.json()) as any;

      if (!result.status) {
        throw new Error(result.message || 'Paystack initialization failed');
      }

      return {
        authorizationUrl: result.data.authorization_url,
        accessCode: result.data.access_code,
        reference: result.data.reference,
      };
    } catch (error: any) {
      console.error('Paystack initialize error:', error);
      throw new functions.https.HttpsError(
        'internal',
        error.message || 'Payment initialization failed'
      );
    }
  }
);

/**
 * Callable function: verify a Paystack transaction and record the payment.
 * Creates a Payment document, updates obligations, generates receipt.
 */
export const verifyPaystackTransaction = functions
  .runWith({ secrets: ['PAYSTACK_SECRET_KEY'] })
  .https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Authentication required'
      );
    }

    const callerUid = context.auth.uid;
    const { reference, memberId, obligationIds, amountPaid, organizationId, branchId, memberName, meetingId } = data;
    if (!reference || !memberId || !Array.isArray(obligationIds)) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing or invalid fields: reference, memberId, obligationIds'
      );
    }

    const callerDoc = await db.collection('users').doc(callerUid).get();
    const callerData = callerDoc.data() || {};
    const callerOrgId = (callerData['organizationId'] as string) || '';
    const memberCtx = await resolveMemberContext(memberId);
    const resolvedOrgId = (organizationId as string) || memberCtx.organizationId || callerOrgId;
    const resolvedBranchId = (branchId as string | null) ?? memberCtx.branchId;
    const resolvedMemberName = (memberName as string) || memberCtx.memberName;

    if (!isSuperAdminUser(callerData)) {
      const isSelf = memberCtx.userId === callerUid || memberCtx.memberDocId === callerUid || memberId === callerUid;
      const isOrgExec = hasAnyRole(callerData, FINANCE_ROLES) && (!resolvedOrgId || callerOrgId === resolvedOrgId);
      if (!isSelf && !isOrgExec) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'Not authorized to verify payment for this member'
        );
      }
      if (callerOrgId && resolvedOrgId && callerOrgId !== resolvedOrgId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'Cross-organization payment access denied'
        );
      }
    }

    // Idempotency guard: if this Paystack reference was already recorded, return it
    const existingPay = await db
      .collection('payments')
      .where('paystackReference', '==', reference)
      .limit(1)
      .get();
    if (!existingPay.empty) {
      const existingDoc = existingPay.docs[0];
      const existingReceipt = await db
        .collection('receipts')
        .where('paymentId', '==', existingDoc.id)
        .limit(1)
        .get();
      const existingReceiptDoc = existingReceipt.empty ? null : existingReceipt.docs[0];
      return {
        paymentId: existingDoc.id,
        receiptId: existingReceiptDoc?.id || '',
        receiptNumber: existingReceiptDoc?.data()['receiptNumber'] || '',
        verifiedAmount: Number(existingDoc.data()['amount'] || 0),
        status: existingDoc.data()['status'] || 'approved',
      };
    }

    const secretKey = process.env.PAYSTACK_SECRET_KEY || '';
    if (!secretKey) {
      throw new functions.https.HttpsError(
        'failed-precondition',
        'Paystack secret key not configured'
      );
    }

    try {
      // Verify with Paystack
      const response = await fetch(
        `${PAYSTACK_BASE_URL}/transaction/verify/${encodeURIComponent(reference)}`,
        {
          method: 'GET',
          headers: {
            Authorization: `Bearer ${secretKey}`,
            'Content-Type': 'application/json',
          },
        }
      );

      const result = (await response.json()) as any;

      if (!result.status || result.data?.status !== 'success') {
        throw new functions.https.HttpsError(
          'failed-precondition',
          result.data?.gateway_response || 'Transaction verification failed'
        );
      }

      const verifiedAmount = Number(result.data.amount || 0) / 100; // kobo to naira
      if (!Number.isFinite(verifiedAmount) || verifiedAmount <= 0) {
        throw new functions.https.HttpsError(
          'failed-precondition',
          'Verified payment amount is invalid'
        );
      }
      if (amountPaid !== undefined && Math.abs(verifiedAmount - Number(amountPaid)) > 1) {
        throw new functions.https.HttpsError(
          'failed-precondition',
          'Verified Paystack amount does not match expected payment amount'
        );
      }

      const now = admin.firestore.Timestamp.now();
      const paymentRef = db.collection('payments').doc();
      const receiptRef = db.collection('receipts').doc();
      const paymentNumber = `PAY-${Date.now()}`;
      const receiptNumber = `RCP-${Date.now()}`;

      await db.runTransaction(async (tx) => {
        const obligationRefs = (obligationIds as string[]).map((id) =>
          db.collection('obligations').doc(id)
        );
        const obligationSnaps =
          obligationRefs.length > 0 ? await tx.getAll(...obligationRefs) : [];

        const { allocations, updates } = buildBalancedAllocations(
          obligationSnaps,
          verifiedAmount
        );

        for (const u of updates) {
          tx.update(u.ref, u.data);
        }

        tx.set(paymentRef, {
          organizationId: resolvedOrgId,
          branchId: resolvedBranchId,
          paymentReference: paymentNumber,
          memberId: memberCtx.memberDocId,
          memberName: resolvedMemberName,
          amount: verifiedAmount,
          method: 'online',
          status: 'approved',
          allocations,
          paystackReference: reference,
          paystackResponse: result.data,
          ...(meetingId ? { meetingId } : {}),
          verifiedBy: 'system',
          verifiedAt: now,
          createdAt: now,
        });

        tx.set(receiptRef, {
          organizationId: resolvedOrgId,
          branchId: resolvedBranchId,
          paymentId: paymentRef.id,
          paymentReference: paymentNumber,
          memberId: memberCtx.memberDocId,
          memberName: resolvedMemberName,
          receiptNumber,
          amount: verifiedAmount,
          method: 'online',
          paystackReference: reference,
          paymentDate: now,
          allocatedObligations: allocations,
          createdAt: now,
          paidAt: now,
        });
      });

      return {
        paymentId: paymentRef.id,
        receiptId: receiptRef.id,
        receiptNumber,
        verifiedAmount,
        status: 'approved',
      };
    } catch (error: any) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }
      console.error('Paystack verify error:', error);
      throw new functions.https.HttpsError(
        'internal',
        error.message || 'Transaction verification failed'
      );
    }
  }
);

/**
 * Callable function: record a cash payment.
 * Creates an APPROVED payment, updates obligations atomically, generates receipt.
 */
export const recordCashPayment = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Authentication required'
      );
    }

    const callerUid = context.auth.uid;

    // Verify caller has treasurer, financialSecretary, or admin role
    const userDoc = await db.collection('users').doc(callerUid).get();
    if (!userDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'User not found');
    }

    const callerData = userDoc.data() || {};
    if (!hasAnyRole(callerData, FINANCE_ROLES)) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Only treasurers, financial secretaries, presidents, or admins can record cash payments'
      );
    }

    const { memberId, obligationIds, amount, notes, recordedBy, organizationId, branchId, memberName, meetingId } = data;
    const parsedAmount = Number(amount);
    if (!memberId || !recordedBy || !Number.isFinite(parsedAmount) || parsedAmount <= 0) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing or invalid fields: memberId, positive amount, recordedBy'
      );
    }

    const memberCtx = await resolveMemberContext(memberId);
    const callerOrgId = (callerData['organizationId'] as string) || '';
    const resolvedOrgId = (organizationId as string) || memberCtx.organizationId || callerOrgId;
    const resolvedBranchId = (branchId as string | null) ?? memberCtx.branchId;
    const resolvedMemberName = (memberName as string) || memberCtx.memberName;

    if (!isSuperAdminUser(callerData) && callerOrgId && resolvedOrgId && callerOrgId !== resolvedOrgId) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Cannot record payments for another organization'
      );
    }

    const now = admin.firestore.Timestamp.now();
    const safeObligationIds = Array.isArray(obligationIds) ? (obligationIds as string[]) : [];
    const paymentRef = db.collection('payments').doc();
    const receiptRef = db.collection('receipts').doc();
    const paymentNumber = `PAY-${Date.now()}`;
    const receiptNumber = `RCP-${Date.now()}`;

    await db.runTransaction(async (tx) => {
      const obligationRefs = safeObligationIds.map((id) =>
        db.collection('obligations').doc(id)
      );
      const obligationSnaps =
        obligationRefs.length > 0 ? await tx.getAll(...obligationRefs) : [];

      const { allocations, updates } = buildBalancedAllocations(
        obligationSnaps,
        parsedAmount
      );

      for (const u of updates) {
        tx.update(u.ref, u.data);
      }

      tx.set(paymentRef, {
        organizationId: resolvedOrgId,
        branchId: resolvedBranchId,
        paymentReference: paymentNumber,
        memberId: memberCtx.memberDocId,
        memberName: resolvedMemberName,
        amount: parsedAmount,
        method: 'cash',
        status: 'approved',
        allocations,
        notes: notes || '',
        ...(meetingId ? { meetingId } : {}),
        recordedBy,
        verifiedBy: recordedBy,
        verifiedAt: now,
        createdAt: now,
      });

      tx.set(receiptRef, {
        organizationId: resolvedOrgId,
        branchId: resolvedBranchId,
        paymentId: paymentRef.id,
        paymentReference: paymentNumber,
        memberId: memberCtx.memberDocId,
        memberName: resolvedMemberName,
        receiptNumber,
        amount: parsedAmount,
        method: 'cash',
        paymentDate: now,
        allocatedObligations: allocations,
        createdAt: now,
      });
    });

    return {
      paymentId: paymentNumber,
      documentId: paymentRef.id,
      receiptId: receiptRef.id,
      receiptNumber,
    };
  }
);

/**
 * Callable function: submit a bank transfer for verification.
 * Creates a PENDING payment with transfer details and receipt URL.
 */
export const submitBankTransfer = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Authentication required'
      );
    }

    const callerUid = context.auth.uid;
    const { memberId, obligationIds, amount, transferReference, bankName, receiptUrl, notes, organizationId, branchId, memberName, meetingId } = data;
    const parsedAmount = Number(amount);
    if (!memberId || !transferReference || !bankName || !receiptUrl || !Number.isFinite(parsedAmount) || parsedAmount <= 0) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing or invalid fields: memberId, positive amount, transferReference, bankName, receiptUrl'
      );
    }

    const callerDoc = await db.collection('users').doc(callerUid).get();
    const callerData = callerDoc.data() || {};
    const callerOrgId = (callerData['organizationId'] as string) || '';
    const memberCtx = await resolveMemberContext(memberId);
    const resolvedOrgId = (organizationId as string) || memberCtx.organizationId || callerOrgId;
    const resolvedBranchId = (branchId as string | null) ?? memberCtx.branchId;
    const resolvedMemberName = (memberName as string) || memberCtx.memberName;

    if (!isSuperAdminUser(callerData)) {
      const isSelf = memberCtx.userId === callerUid || memberCtx.memberDocId === callerUid || memberId === callerUid;
      const isOrgExec = hasAnyRole(callerData, FINANCE_ROLES) && (!resolvedOrgId || callerOrgId === resolvedOrgId);
      if (!isSelf && !isOrgExec) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'Not authorized to submit a transfer for this member'
        );
      }
      if (callerOrgId && resolvedOrgId && callerOrgId !== resolvedOrgId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'Cross-organization payment access denied'
        );
      }
    }

    const safeObligationIds = Array.isArray(obligationIds) ? (obligationIds as string[]) : [];
    const obligationRefs = safeObligationIds.map((id) => db.collection('obligations').doc(id));
    const obligationSnaps = obligationRefs.length > 0 ? await db.getAll(...obligationRefs) : [];
    const { allocations } = buildBalancedAllocations(obligationSnaps, parsedAmount);

    const now = admin.firestore.Timestamp.now();
    const paymentRef = db.collection('payments').doc();
    const paymentNumber = `PAY-${Date.now()}`;
    await paymentRef.set({
      organizationId: resolvedOrgId,
      branchId: resolvedBranchId,
      paymentReference: paymentNumber,
      memberId: memberCtx.memberDocId,
      memberName: resolvedMemberName,
      amount: parsedAmount,
      method: 'bankTransfer',
      status: 'pending',
      allocations,
      transferReference,
      bankName,
      transferProofUrl: receiptUrl,
      ...(meetingId ? { meetingId } : {}),
      notes: notes || '',
      createdAt: now,
    });

    return {
      paymentId: paymentRef.id,
      paymentReference: paymentNumber,
    };
  }
);

/**
 * Callable function: verify (approve or reject) a pending payment.
 * On approve: atomically updates payment status, obligations, and generates receipt.
 * On reject: updates status to rejected.
 */
export const verifyPayment = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Authentication required'
      );
    }

    const callerUid = context.auth.uid;

    // Verify caller has treasurer, financial secretary, or admin role
    const userDoc = await db.collection('users').doc(callerUid).get();
    if (!userDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'User not found');
    }

    const callerData = userDoc.data() || {};
    if (!hasAnyRole(callerData, FINANCE_ROLES)) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Only treasurers, financial secretaries, presidents, or admins can verify payments'
      );
    }

    const { paymentId, action, verifiedBy, notes } = data;
    if (!paymentId || !action || !verifiedBy) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Missing required fields: paymentId, action, verifiedBy'
      );
    }

    if (!['approve', 'reject'].includes(action)) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'action must be either "approve" or "reject"'
      );
    }

    const callerOrgId = (callerData['organizationId'] as string) || '';
    const now = admin.firestore.Timestamp.now();
    const paymentRef = db.collection('payments').doc(paymentId);
    let receiptId: string | undefined;

    await db.runTransaction(async (tx) => {
      const paymentSnap = await tx.get(paymentRef);
      if (!paymentSnap.exists) {
        throw new functions.https.HttpsError('not-found', 'Payment not found');
      }

      const paymentData = paymentSnap.data()!;
      if (paymentData['status'] !== 'pending') {
        throw new functions.https.HttpsError(
          'failed-precondition',
          `Payment is already ${paymentData['status']}`
        );
      }

      let paymentOrgId = (paymentData['organizationId'] as string) || '';
      let paymentBranchId = (paymentData['branchId'] as string | null) ?? null;
      let memberName = (paymentData['memberName'] as string) || 'Member';
      if (!paymentOrgId && typeof paymentData['memberId'] === 'string') {
        const mCtx = await resolveMemberContext(paymentData['memberId']);
        paymentOrgId = mCtx.organizationId;
        paymentBranchId = paymentBranchId ?? mCtx.branchId;
        memberName = memberName === 'Member' ? mCtx.memberName : memberName;
      }

      if (!isSuperAdminUser(callerData) && callerOrgId && paymentOrgId && callerOrgId !== paymentOrgId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'Cannot verify payments from another organization'
        );
      }

      if (action === 'reject') {
        tx.update(paymentRef, {
          status: 'rejected',
          verifiedBy,
          verifiedAt: now,
          notes: notes || paymentData['notes'] || '',
          updatedAt: now,
        });
        return;
      }

      const rawAllocations = Array.isArray(paymentData['allocations'])
        ? (paymentData['allocations'] as Array<{ obligationId: string; amount: number }>)
        : [];

      const obligationRefs = rawAllocations
        .filter((a) => typeof a?.obligationId === 'string' && a.obligationId.length > 0)
        .map((a) => db.collection('obligations').doc(a.obligationId));
      const obligationSnaps =
        obligationRefs.length > 0 ? await tx.getAll(...obligationRefs) : [];

      for (let i = 0; i < obligationSnaps.length; i++) {
        const snap = obligationSnaps[i];
        if (!snap.exists) continue;
        const allocAmount = Number(rawAllocations[i]?.amount || 0);
        if (allocAmount <= 0) continue;

        const obligationData = snap.data()!;
        const currentPaid = Number(obligationData['paidAmount'] || 0);
        const totalAmount = Number(obligationData['amount'] || 0);
        const newPaid = currentPaid + allocAmount;
        const newOutstanding = Math.max(0, totalAmount - newPaid);
        const newStatus = newOutstanding <= 0.01 ? 'paid' : newPaid > 0 ? 'partial' : 'unpaid';

        tx.update(snap.ref, {
          paidAmount: newPaid,
          outstandingBalance: newOutstanding,
          status: newStatus,
          settledAt: newStatus === 'paid' ? now : obligationData['settledAt'] || null,
          updatedAt: now,
        });
      }

      tx.update(paymentRef, {
        ...(paymentOrgId && !paymentData['organizationId'] ? { organizationId: paymentOrgId } : {}),
        status: 'approved',
        verifiedBy,
        verifiedAt: now,
        notes: notes || paymentData['notes'] || '',
        updatedAt: now,
      });

      const receiptRef = db.collection('receipts').doc();
      const receiptNumber = `RCP-${Date.now()}`;
      receiptId = receiptRef.id;
      tx.set(receiptRef, {
        organizationId: paymentOrgId,
        branchId: paymentBranchId,
        paymentId,
        paymentReference: paymentData['paymentReference'] || paymentId,
        memberId: paymentData['memberId'],
        memberName,
        receiptNumber,
        amount: Number(paymentData['amount']),
        method: paymentData['method'] || 'bankTransfer',
        paymentDate: now,
        allocatedObligations: rawAllocations.map((a) => ({
          obligationId: a.obligationId,
          amount: a.amount,
        })),
        createdAt: now,
      });
    });

    return {
      success: true,
      paymentId,
      ...(receiptId ? { receiptId } : {}),
    };
  }
);
