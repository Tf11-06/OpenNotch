# Security Policy

## Supported versions

Only the latest release of OpenNotch gets security fixes.

## Reporting a vulnerability

Please don't open a public issue for security problems. Report them privately through GitHub instead:
go to the **Security** tab of this repository and choose **Report a vulnerability**.

Include what you found, how to reproduce it, and the OpenNotch and macOS versions you used. You'll get a reply
within a week, and a fix or a plan once the report is confirmed.

Areas that matter most:

- **agentic coding approvals**: the local socket and `--agent-hook` helper that let agents ask for permission.
- **Credentials**: tokens saved in Settings, which are kept in the macOS Keychain.
- **Files dropped on the notch**: the Shelf and the To PDF tile.
