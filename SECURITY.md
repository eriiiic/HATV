# Security policy

HASS TV Companion stores a Home Assistant access token on the Apple TV and can control locks, alarms and garage doors, so security reports matter.

## Reporting a vulnerability

Please **don't open a public issue**. Report it privately with GitHub's [private vulnerability reporting](https://github.com/eriiiic/HATV/security/advisories/new), or by email to support@delattre.me.

Include the affected version, steps to reproduce, and the impact you see. You should get an answer within a few days.

## Scope

In scope: this app and its Top Shelf extension, for example token handling and Keychain storage, the QR / LAN pairing server, URL and header scoping, and the guest mode and passcode protections.

Out of scope: vulnerabilities in Home Assistant itself (report those to the [Home Assistant project](https://www.home-assistant.io/security/)) or in third-party dependencies (report those upstream).
