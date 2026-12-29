# FirestoreSchema.md

> **AgePay Firestore Database Schema**
>
> **Version:** 1.0.0
> **Last Updated:** July 2026
> **Status:** Active

---

## Overview

This document defines the Cloud Firestore database structure for AgePay.

The schema is designed to support:

* Multi-tenancy
* Financial integrity
* Offline synchronization
* Scalability
* Auditability
* High-performance queries

Every business document belongs to exactly one organization.

---

## Design Principles

## Multi-Tenant

Every business record must include:

```text
organizationId
```

All queries must be scoped by `organizationId`.

---

## Immutable Financial Records

The following collections are immutable:

* payments
* ledger
* refunds
* audit_logs
* penalty_waivers

Records are never edited or deleted after completion.

---

## Standard Fields

Every document should contain:

```json
{
  "id": "",
  "organizationId": "",
  "createdAt": "",
  "updatedAt": "",
  "createdBy": "",
  "updatedBy": "",
  "isDeleted": false
}
```

---

## Database Structure

```text
organizations/
    {organizationId}

users/
    {userId}

roles/
    {roleId}

permissions/
    {permissionId}

invitations/
    {invitationId}

audit_logs/
    {auditId}
```

Each organization owns its business data.

---

## Organization Collection

```text
organizations/
    {organizationId}
```

Example

```json
{
  "id": "",
  "name": "",
  "slug": "",
  "description": "",
  "contactEmail": "",
  "contactPhone": "",
  "address": "",
  "isActive": false,
  "openForJoin": false,
  "verificationStatus": "pending_verification | verified | rejected",
  "cacNumber": "",
  "townUnionName": "",
  "townUnionContact": "",
  "founderNinOrBvn": "",
  "secretaryNinOrBvn": "",
  "bankName": "",
  "accountNumber": "",
  "accountName": "",
  "isBankVerified": true,
  "bankAccountType": "association | super_admin_override",
  "bankVerificationOverridden": false,
  "bankVerificationOverrideReason": "Former corporate registered name prior to rebrand",
  "bankVerificationOverriddenBy": "SuperAdmin email",
  "bankVerificationOverriddenAt": "Timestamp",
  "subscriptionTier": "trial | starter | pro | national",
  "subscriptionStatus": "active | pending_verification | expired",
  "subscriptionExpiresAt": "Timestamp",
  "isTrial": true,
  "licenseProofUrl": "https://storage.googleapis.com/.../receipt.jpg",
  "licensePaymentReference": "ZEN-TRF-123456",
  "licensePaymentBank": "First Bank of Nigeria",
  "licensePaymentAmount": 35000,
  "licenseSubmittedAt": "Timestamp",
  "licenseSubmittedBy": "Executive email",
  "licenseVerifiedBy": "SuperAdmin email",
  "licenseApprovedAt": "Timestamp",
  "licenseRejectionReason": "",
  "licenseRejectedBy": "SuperAdmin email",
  "licenseRejectedAt": "Timestamp",
  "memberCount": 0,
  "createdAt": "",
  "updatedAt": ""
}
```

---

## License Payments Collection

```text
license_payments/
    {paymentId}
```

Immutable audit log tracking each organization's annual license payment proof submission, approval, or rejection across subscription cycles.

Example

```json
{
  "id": "",
  "organizationId": "",
  "organizationName": "",
  "amount": 35000,
  "bankName": "GTBank",
  "reference": "TRF-2026-001",
  "proofUrl": "https://storage.googleapis.com/...",
  "status": "pending | approved | rejected",
  "submittedBy": "president@org.com",
  "createdBy": "uid",
  "verifiedBy": "superadmin@agepay.com",
  "rejectionReason": "",
  "verifiedAt": "Timestamp",
  "newExpiresAt": "Timestamp",
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp"
}
```

---

## Members Collection

```text
organizations/

    {organizationId}

        members/

            {memberId}
```

Example

```json
{
  "id": "",
  "organizationId": "",
  "userId": "",
  "membershipNumber": "",
  "fullName": "",
  "email": "",
  "phone": "",
  "photoUrl": "",
  "gender": "",
  "status": "active",
  "joinedAt": "",
  "roleId": "",
  "permissions": [],
  "isEnrolledInNational": false,
  "enrolledInNationalAt": null,
  "enrolledInNationalBy": null
}
```

> **Super Admin Membership Provisioning:** When a Super Admin affiliates with their Home Organisation & Branch in their Admin Profile, a corresponding `MemberModel` record is synchronized or created in `members/` (`status: "approved"`, `isActive: true`, `duesStanding: "cleared"`, `role: "superAdmin"`). This links their personal identity to their chosen community tenant without compromising their global platform authority.

---

## Roles Collection

```text
organizations/

    {organizationId}

        roles/

            {roleId}
```

Example

```json
{
  "name": "Treasurer",
  "description": "",
  "permissions": []
}
```

---

## Contributions Collection

```text
organizations/

    {organizationId}

        contributions/

            {contributionId}
```

Example

```json
{
  "id": "",
  "title": "",
  "type": "monthly_due",
  "amount": 5000,
  "currency": "NGN",
  "frequency": "monthly",
  "penaltyEnabled": true,
  "penaltyAmount": 500,
  "dueDate": "",
  "status": "active"
}
```

---

## Member Contributions

Tracks each member's payment obligation.

```text
organizations/

    {organizationId}

        member_contributions/

            {recordId}
```

Example

```json
{
  "memberId": "",
  "contributionId": "",
  "expectedAmount": 5000,
  "paidAmount": 3000,
  "balance": 2000,
  "status": "partial"
}
```

---

## Payments Collection

```text
organizations/

    {organizationId}

        payments/

            {paymentId}
```

Example

```json
{
  "organizationId": "",
  "branchId": "",
  "paymentReference": "",
  "memberId": "",
  "contributionId": "",
  "amount": 5000,
  "currency": "NGN",
  "paymentMethod": "paystack",
  "status": "approved",
  "providerReference": "",
  "meetingId": "meeting123", // Linked meeting ID for sitting dues / meeting-day contributions
  "paidAt": "",
  "verifiedBy": ""
}
```

---

## Receipts Collection

Top-level `receipts/{receiptId}` records always carry `organizationId` and optional `branchId` alongside `paymentId`, `memberId`, `receiptNumber`, `amount`, `method`, `paymentDate`, and `allocatedObligations`.

---

## Ledger Collection

Every successful payment creates a ledger record.

```text
organizations/

    {organizationId}

        ledger/

            {ledgerEntryId}
```

Example

```json
{
  "transactionType": "credit",
  "paymentId": "",
  "amount": 5000,
  "balanceAfter": "",
  "description": "",
  "postedAt": ""
}
```

Ledger entries are immutable.

---

## Expenses Collection

```text
organizations/

    {organizationId}

        expenses/

            {expenseId}
```

Example

```json
{
  "organizationId": "",
  "branchId": "",
  "title": "",
  "category": "",
  "amount": "",
  "requestedBy": "",
  "approvedBy": "",
  "status": "approved",
  "receiptUrl": ""
}
```

Approved expenses are immutable and cannot be modified or deleted by standard executives.

---

## Meetings Collection

```text
organizations/

    {organizationId}

        meetings/

            {meetingId}
```

Example

```json
{
  "id": "meeting123",
  "organizationId": "org_abc",
  "title": "Quarterly General Assembly",
  "venue": "Aba Civic Centre",
  "meetingDate": "Timestamp",
  "sittingDuesAmount": 2000.0, // Fixed baseline dues configured by Secretariat; individuals may customize amount when paying
  "minutesText": "Detailed proceedings, financial resolutions, and welfare allocations.",
  "minutesFileUrl": "https://storage.googleapis.com/.../minutes_scan.pdf",
  "minutesFileName": "minutes_scan.pdf",
  "targetAudience": "all", // "all" | "executives"
  "scope": "branch", // "branch" | "national"
  "branchId": "branch_aba", // null for global national meetings
  "createdBy": "secretary_uid",
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp"
}
```

---

## Meeting RSVPs & Excuses Collection

```text
meeting_rsvps/
    {meetingId}_{memberId}
```

Example

```json
{
  "id": "meeting123_member456",
  "organizationId": "org_abc",
  "meetingId": "meeting123",
  "memberId": "member456",
  "memberName": "Emeka Okafor",
  "status": "excused", // "attending" | "late" | "excused"
  "reason": "Out of town for business trip",
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp",
  "createdBy": "member456"
}
```

---

## Attendance Collection

```text
organizations/

    {organizationId}

        attendance/

            {attendanceId}
```

Example

```json
{
  "meetingId": "",
  "memberId": "",
  "status": "present",
  "checkedInAt": ""
}
```

---

## Projects Collection

```text
organizations/

    {organizationId}

        projects/

            {projectId}
```

Example

```json
{
  "title": "",
  "budget": "",
  "spent": "",
  "status": "active",
  "startDate": "",
  "endDate": ""
}
```

---

## Notifications Collection

```text
organizations/

    {organizationId}

        notifications/

            {notificationId}
```

Example

```json
{
  "title": "",
  "body": "",
  "type": "",
  "memberId": "",
  "isRead": false,
  "createdAt": ""
}
```

---

## Reports Collection

```text
organizations/

    {organizationId}

        reports/

            {reportId}
```

Stores generated reports.

Example

```json
{
  "title": "",
  "type": "",
  "generatedBy": "",
  "generatedAt": "",
  "downloadUrl": ""
}
```

---

## Audit Logs

Every important system action generates an audit record.

```text
audit_logs/

    {auditId}
```

Example

```json
{
  "organizationId": "",
  "userId": "",
  "action": "PAYMENT_CREATED",
  "entity": "payment",
  "entityId": "",
  "oldValue": {},
  "newValue": {},
  "timestamp": "",
  "ipAddress": "",
  "device": ""
}
```

Audit logs must never be edited.

---

## Invitations Collection

```text
organizations/

    {organizationId}

        invitations/

            {invitationId}
```

Stores pending member invitations.

---

## File Storage

Firebase Storage paths & upload rules cover:

* `/receipts/**` (10 MB upload cap)
* `/license_proofs/**` (10 MB upload cap)
* `/meetings/**` (25 MB upload cap)
* `/documents/**` (25 MB upload cap)

```text
organizations/

    organizationId/

        logos/

        profile_photos/

        receipts/

        payment_proofs/

        meeting_documents/

        project_documents/

        reports/
```

---

## Recommended Firestore Indexes

Repository streams filter by `organizationId` using single-field queries and perform secondary filtering and sorting in memory so screens load reliably even before composite indexes are built. `firestore.indexes.json` also tracks composite indexes for:

### Payments

* organizationId
* memberId
* paidAt

---

### Contributions

* organizationId
* status
* dueDate

---

### Expenses

* organizationId
* status
* createdAt

---

### Meetings

* organizationId
* meetingDate

---

### Notifications

* organizationId
* memberId
* isRead

---

### Reports

* organizationId
* generatedAt

---

## Security Rules

Every Firestore request must validate:

* User is authenticated.
* User belongs to the organization.
* User has required permission.
* Document belongs to the same organization.

Never allow unrestricted collection access.

---

## Offline Support

The following collections should be cached in Hive:

* organizations
* members
* roles
* contributions
* member_contributions
* meetings
* attendance
* notifications
* projects

Sensitive financial collections should always synchronize with Firestore before updates.

---

## Future Collections

The schema is designed for future expansion.

Potential collections include:

```text
loans/

loan_payments/

investments/

shares/

budgets/

assets/

inventory/

vendors/

procurement/

events/

surveys/

polls/

support_tickets/
```

---

## Announcements Collection

```text
announcements/
    {announcementId}
```

Example

```json
{
  "id": "ann_123",
  "organizationId": "org_abc",
  "title": "General Assembly & Welfare Review",
  "body": "1. Opening prayer & remarks\n2. Previous minutes adoption\n3. Financial reports & levies\n4. Civic project updates\n5. A.O.B & adjournment",
  "category": "meeting", // "meeting" | "general" | "emergency" | "contribution" | "event" | "financialNotice"
  "venue": "Aba Town Hall",
  "announcementDate": "Timestamp", // contains both date and time (e.g. 10:00 AM)
  "isPinned": false,
  "isScheduled": false,
  "scheduledAt": null,
  "targetAudience": "branch", // "all" | "allExecutives" | "nationalExecutives" | "branch" | "branchExecutives"
  "targetBranchId": "branch_aba",
  "targetBranchName": "Aba Branch",
  "createdBy": "sec_uid",
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp"
}
```

---

## Collection Relationships

```text
Organization
│
├── Members
│
├── Roles
│
├── Contributions
│
│   └── Member Contributions
│
├── Payments
│
├── Ledger
│
├── Expenses
│
├── Meetings
│
│   └── Attendance
│
├── Projects
│
├── Notifications
│
├── Reports
│
├── Penalty Waivers
│
└── Invitations
```

---

## Best Practices

* Keep documents under Firestore size limits.
* Avoid unnecessary nested collections.
* Use server timestamps where possible.
* Use transactions for financial operations.
* Batch writes for related updates.
* Never expose financial collections without authorization.
* Always validate `organizationId`.
* Soft-delete non-financial records when required.
* Never hardcode document paths.
* Keep Firestore rules synchronized with application permissions.

---

## System Configuration Schema

### Collection: `system_settings`

Document: `global_config`

Controls platform-wide system operational configuration, gateway switches, and security thresholds for the Super Admin:

```json
{
  "paymentEnvironment": "live",
  "paystackPublicKey": "pk_live_...",
  "flutterwavePublicKey": "FLWPUBK_...",
  "feeBearer": "member",
  "currency": "NGN",
  "dualApprovalExpenseThreshold": 50000.0,
  "requirePresidentApproval": true,
  "maxUploadSizeBytes": 10485760,
  "sessionTimeoutMinutes": 60,
  "companyBankName": "Zenith Bank",
  "companyAccountName": "AgePay Technologies Ltd",
  "companyAccountNumber": "1012345678",
  "annualLicenseFee": 35000.0,
  "pushNotificationsEnabled": true,
  "smsNotificationsEnabled": true,
  "smsProvider": "Termii",
  "emailNotificationsEnabled": true,
  "maintenanceMode": false,
  "maintenanceMessage": "System is undergoing scheduled maintenance. Please check back shortly.",
  "updatedAt": "Timestamp",
  "updatedBy": "admin@agepay.com"
}
```

---

## In-App Audio Calling Schema

### Collection: `calls`

Path: `calls/{callId}`

Manages WebRTC signaling and active call sessions between members within an organization:

```json
{
  "id": "call_12345",
  "organizationId": "org_abc",
  "branchId": "branch_xyz",
  "callerId": "user_caller_uid",
  "callerName": "John Doe",
  "callerRole": "President",
  "receiverId": "user_receiver_uid",
  "receiverName": "Jane Smith",
  "receiverPhone": "+2348012345678",
  "status": "calling",
  "callType": "audio",
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp",
  "endedAt": "Timestamp"
}
```

**Security Rules Summary:**
* **Read:** Call participants (`callerId` or `receiverId`) and Super Admin only (allows participant collection queries filtering by `receiverId` or `callerId`).
* **Create:** Authenticated callers whose `callerId` matches `request.auth.uid` (or Super Admin) with mandatory schema validation (`callerId`, `receiverId`, `organizationId`, `status`).
* **Update:** Authenticated participants (`callerId` or `receiverId`) or Super Admin (with schema validation and immutable participant/organization IDs).
* **Delete:** Strictly restricted to Super Admin.


---

## Related Documents

* BusinessRules.md
* ContributionEngine.md
* PaymentArchitecture.md
* PermissionSystem.md
* OfflineArchitecture.md
* Reporting.md
* ARCHITECTURE.md
* PROJECT_RULES.md

---

## Summary

The AgePay Firestore schema is designed to provide a secure, scalable, and maintainable foundation for multi-tenant financial management. It enforces organization isolation, protects financial integrity, supports offline synchronization, and allows the platform to evolve without major structural changes.
