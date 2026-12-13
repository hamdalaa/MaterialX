# Security and privacy

For a sensitive issue, use [private vulnerability reporting](https://github.com/hamdalaa/pixel-flight-deck/security/advisories/new). Include the affected commit and a minimal example with synthetic data. Keep device details, secrets and raw reports out of public issues.

## Local access

- Run the service only on a trusted Mac account. Keep ports 8498 and 5867 on loopback. Avoid forwarding them or exposing the dashboard through a public proxy.
- The pairing shortcut supplies a short-lived code. The browser stores a longer-lived local key. Unpairing clears that browser's saved copy. To revoke all clients, stop the service, move `dashboard.key` out of the support folder, restart the service and pair again.
- The MCP server trusts its stdio client. Require confirmation for tools that change state or access sensitive output. Screenshots, app details and tool results may be sent to a model provider by the client.
- Treat device content, APK metadata and tool output as untrusted data. Use authorized test applications. APK inspection runs with your Mac account's permissions.
- Some operations restart Android or replace its current state. Preserve important data independently. Disabling Magisk can still leave a privileged Android debug shell.
- Keep screenshots, VM images, pairing files, logs, archives, test APKs and recovery ledgers out of commits and support requests.
