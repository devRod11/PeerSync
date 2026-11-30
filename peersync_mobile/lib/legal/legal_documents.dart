const String userAgreementVersion = '3.0';
const String privacyPolicyVersion = '3.0';

const String userAgreementTitle = 'PeerSync User Agreement';

const String userAgreementText = '''
PEERSYNC USER AGREEMENT

Effective Date: November 30, 2026
Version: 3.0

1. ABOUT PEERSYNC

PeerSync is an independent academic project designed to support collaboration and milestone tracking for student capstone projects. It provides tools for Professors and Students to manage academic projects, groups, milestones, tasks, submissions, announcements, and notifications.

By accessing PeerSync, you agree to follow this User Agreement.

2. ACCOUNT RESPONSIBILITIES

You agree to:
• Use only the account assigned or authorized for you.
• Keep your login credentials and verification information confidential.
• Provide accurate information when using PeerSync.
• Notify the PeerSync Project Team if you suspect unauthorized access to your account.
• Use the application only for its intended academic purposes.

You must not share your account with another person or attempt to access another user's account.

3. ACCEPTABLE USE

You agree not to:
• Access, modify, delete, or interfere with information you are not authorized to use.
• Upload malicious files, harmful software, or content unrelated to legitimate academic activities.
• Submit work that violates applicable academic rules or another person's rights.
• Disrupt the availability, security, or normal operation of PeerSync.
• Misuse announcements, notifications, messaging-related features, or project records.

4. ACADEMIC PROJECT INFORMATION

PeerSync allows authorized users to create and manage academic information, including project details, group membership, milestones, tasks, submissions, and feedback.

Students are responsible for submitting appropriate and accurate academic files. Professors are responsible for using their authorized access appropriately when managing projects, reviewing submissions, and providing feedback.

Access to project information depends on the user's role and permissions.

5. FILE SUBMISSIONS AND EXTERNAL SERVICES

PeerSync may use Google Drive to store submitted academic files. It may also use Google Calendar for optional student deadline synchronization, Firebase services for authentication and application data, Firebase Cloud Messaging for notifications, and email services for account verification and notifications.

Use of these services is subject to the applicable third-party terms and privacy policies. Availability and functionality may depend on those providers.

6. NOTIFICATIONS AND EMAILS

PeerSync may send in-app notifications, device notifications, and relevant email messages for account security and academic activities.

You are responsible for keeping your registered email address accessible and for reviewing important project-related notifications.

7. ACCOUNT ACCESS AND SUSPENSION

Access may be restricted or an account may be deactivated when necessary to protect the application, its users, or academic records, or when an account is no longer authorized to use PeerSync.

8. SERVICE AVAILABILITY

PeerSync is an academic project and is provided for educational and project-demonstration purposes. Features may be modified, temporarily unavailable, or discontinued during development and maintenance.

The project team will take reasonable steps to protect application data but cannot guarantee uninterrupted service or that the application will always be free from errors.

9. PRIVACY

Your use of PeerSync involves the processing of personal information. Please read the PeerSync Privacy Policy to understand what information is collected, why it is used, how it is protected, and what rights may apply to you.

This Agreement does not remove or limit rights granted to you under applicable data protection laws.

10. CHANGES TO THIS AGREEMENT

The PeerSync Project Team may update this Agreement when application features, project requirements, or applicable rules change. If a material update requires renewed acceptance, you will be asked to review and accept the updated version before continuing to use the application.

11. CONTACT

For questions about this Agreement, contact:

PeerSync Project Team
Email: bigtas.rodic@gmail.com

12. ACCEPTANCE

By checking the User Agreement acceptance checkbox, you confirm that you have read and agree to follow the terms of this Agreement.
''';

const String privacyPolicyTitle = 'PeerSync Privacy Policy';

const String privacyPolicyText = '''
PEERSYNC PRIVACY POLICY

Effective Date: November 30, 2026
Version: 1.0

1. INTRODUCTION

PeerSync is an independent academic project that provides collaborative milestone tracking and automated notifications for student capstone projects.

This Privacy Policy explains how the PeerSync Project Team collects, uses, stores, and protects personal information when you use the application.

PeerSync has not appointed a Data Protection Officer (DPO). The PeerSync Project Team serves as the project's contact for privacy-related questions and requests.

2. INFORMATION WE COLLECT

Depending on how you use PeerSync, the application may process the following information:

A. Account Information
• Display name
• Email address
• Firebase user identifier
• Account role (Professor or Student)
• Account status and account creation information

B. Academic and Project Information
• Class and project details
• Group membership and leadership information
• Milestones and deadlines
• Tasks and task assignments
• Submitted files and file metadata
• Submission status and Professor feedback
• Announcements and notification records

C. Authentication and Security Information
• Authentication-related identifiers and records
• Professor one-time password verification and session records
• Device notification tokens
• Account activity and technical information needed to operate and secure the application

D. Optional Integration Information
• Google Calendar connection and synchronization information when a Student connects the service
• Google Drive file references and submission metadata
• Information required to deliver email notifications and digests

PeerSync does not require Students to connect their personal Google Drive accounts for ordinary file submissions. Submitted files are handled through the project's shared Google Drive integration.

3. WHY WE USE YOUR INFORMATION

Information is processed for purposes such as:
• Creating, authenticating, and managing user accounts.
• Applying Professor and Student access permissions.
• Managing classes, projects, groups, milestones, and tasks.
• Receiving and reviewing academic submissions.
• Providing feedback and tracking academic progress.
• Delivering announcements, in-app notifications, device notifications, and email digests.
• Synchronizing deadlines with Google Calendar when a Student chooses to connect it.
• Storing and retrieving submitted files through Google Drive.
• Protecting accounts, preventing unauthorized access, troubleshooting, and maintaining the application.

4. LAWFUL PROCESSING AND YOUR CHOICES

The processing of personal information must have an applicable lawful basis under the Philippine Data Privacy Act of 2012 (Republic Act No. 10173) and its Implementing Rules and Regulations.

Depending on the activity, processing may be necessary to provide the requested application functions, fulfill legitimate academic or operational purposes, comply with legal obligations, or rely on consent where consent is the appropriate lawful basis.

Checking the Privacy Policy acknowledgement box confirms that you have been informed about this Policy. It is not intended to serve as blanket consent for every possible use of personal information.

Optional integrations, such as connecting a personal Google Calendar account, are initiated by the user.

5. THIRD-PARTY SERVICES

PeerSync uses third-party services to operate its features. These may include:

• Firebase Authentication — account authentication.
• Firebase Firestore — application records and data storage.
• Firebase Cloud Messaging — device notifications.
• Google Drive API — storage and retrieval of submitted academic files.
• Google Calendar API — optional synchronization of student deadlines.
• Twilio SendGrid — delivery of verification and notification emails.
• Render — hosting of the PeerSync frontend and backend.

These providers may process information as required to provide their services. Their own privacy policies and security practices also apply.

6. WHO MAY ACCESS YOUR INFORMATION

Access is limited according to application roles and feature permissions.

• Professors may access academic information for the projects and classes they are authorized to manage, including relevant groups, submissions, and feedback.
• Students may access their own account information and the project, group, task, submission, and announcement information made available to them.
• The PeerSync Project Team may access information when necessary for application administration, maintenance, troubleshooting, and security.
• Third-party service providers may process information as needed to provide the services described in this Policy.

PeerSync does not sell personal information.

7. STORAGE AND RETENTION

Information is stored using the project's configured hosting and cloud services.

Personal information and academic records are retained only for as long as reasonably necessary for the academic, operational, security, and other legitimate purposes described in this Policy, or as required by applicable law.

When information is no longer necessary, the project team should arrange for its deletion, disposal, or anonymization, subject to applicable retention obligations and technical limitations of the services used.

8. SECURITY MEASURES

PeerSync uses reasonable technical and organizational safeguards appropriate to an academic project. These may include:
• Firebase Authentication for account authentication.
• Role-based access controls.
• Professor email one-time password verification.
• Backend authorization checks for protected operations.
• Restricted access to application records.
• Protected storage of integration credentials.
• File type and file integrity validation for submissions.
• Account activation and deactivation controls.

No online service can guarantee absolute security. Users should protect their credentials and report suspected unauthorized access promptly.

9. YOUR DATA PRIVACY RIGHTS

Subject to the conditions and limitations under the Data Privacy Act of 2012 and other applicable laws, you may have rights including:
• The right to be informed about the processing of your personal information.
• The right to access your personal information.
• The right to request correction of inaccurate or incomplete information.
• The right to object to processing in circumstances provided by law.
• The right to request erasure or blocking when legally applicable.
• The right to seek damages or lodge a complaint with the National Privacy Commission when applicable.

To submit a privacy-related question or request, contact the PeerSync Project Team at bigtas.rodic@gmail.com.

Requests may require verification of your identity and may be subject to legal, academic-record, security, or technical limitations. The project team will assess requests in accordance with applicable law.

10. CHILDREN AND SENSITIVE PERSONAL INFORMATION

PeerSync is intended for authorized academic users. Users should not upload sensitive personal information or information about other individuals unless it is necessary, authorized, and appropriate for the academic activity.

If information involving a minor or sensitive personal information is involved, the project team should ensure that the processing has an appropriate lawful basis and that applicable legal safeguards are observed.

11. CHANGES TO THIS POLICY

This Policy may be updated when application features, data practices, or legal requirements change.

If a material change requires renewed acknowledgement, users will be asked to review the updated Policy. The latest version and effective date will be made available through PeerSync.

12. CONTACT

For privacy questions, requests, or concerns, contact:

PeerSync Project Team
Email: bigtas.rodic@gmail.com

The project has not appointed a Data Protection Officer. This email is the project's designated contact for privacy-related communications.

For information about the Philippine Data Privacy Act and the National Privacy Commission, visit:
https://privacy.gov.ph/

13. ACKNOWLEDGEMENT

By checking the Privacy Policy acknowledgement checkbox, you confirm that you have been given an opportunity to read and understand this Policy.

This acknowledgement does not waive your rights under Republic Act No. 10173 and is not, by itself, blanket consent to all processing activities.
''';
