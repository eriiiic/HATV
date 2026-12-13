# HASS TV Companion: App Store Connect, field by field

Platform: tvOS · Bundle ID `app.delattre.me.HATV` · Version 3.0 (build 1)
Fields marked **[YOU]** need a value or decision only you can give.

---

## 1. App Information (left sidebar > General > App Information)

| Field | Value |
|---|---|
| Name (30 max) | `HASS TV Companion` |
| Subtitle (30 max) | `Smart home control for your TV` |
| Primary language | English (U.S.) |
| Bundle ID | `app.delattre.me.HATV` |
| SKU | `HATV-TVOS` (any unique string; it can't be changed later) |
| Primary category | Lifestyle |
| Secondary category | Utilities |
| Content Rights | "Yes, it contains, shows or accesses third-party content" → tick "I have the necessary rights". The app shows the user's own Home Assistant data plus optional RainViewer radar tiles. |
| License agreement | Apple standard EULA |

Avoid "Works with Home Assistant" (that's the name of an official certification program) and "Apple TV" in the name or subtitle. Both raise trademark questions in review. The description can say it is a client for Home Assistant, with the disclaimer included below.

### Age Rating (Edit > questionnaire)
Answer **None / No** to everything:
- Violence, sexual content, profanity, horror, drugs/alcohol/tobacco, gambling, contests, medical info: **None**
- Unrestricted web access: **No** (the app only opens the user's own server)
- User-generated content / messaging / chat: **No** (Assist talks to the user's own server, not to other people)
- Advertising: **No** · In-app controls for age/parental: none
- Result: **4+**

---

## 2. Pricing and Availability
- Price: **[YOU]** (Free makes sense: no IAP, no backend)
- Availability: all countries/regions (or your choice)
- Tax category: App Store software (default)

---

## 3. App Privacy

- Privacy Policy URL: **[YOU]** required (e.g. `https://delattre.me/hatv/privacy`). Use the text in section 7 if you need a page.
- Data collection: choose **"No, we do not collect data from this app."**
  - Matches `PrivacyInfo.xcprivacy`: tracking false, no collected data types, no analytics or crash SDK.
  - Everything goes only to the user's own Home Assistant server. Your access token stays in the Apple TV Keychain.
  - RainViewer radar tiles are anonymous image requests with no identifiers or account. That doesn't count as collection under Apple's definition.
- Result shown on the store: **Data Not Collected**.

---

## 4. Version 3.0 page (tvOS App > 3.0 Prepare for Submission)

### Apple TV Screenshots (3840×2160, upload in this order)
Recommended set: `store-shots/final-real/` on the `store-shots` branch. These are real Home Assistant screens with your wallpaper; private details are blurred.
1. 01-dashboard.png
2. 02-areas.png
3. 03-security.png
4. 04-energy.png
5. 05-assist.png
6. 06-ambient.png
7. 07-search.png
8. 08-settings.png

Alternative set from the Sample Home demo: `store-shots/final/`. Plain screens: `store-shots/raw/`.

### Promotional Text (170 max)
```
Control your Home Assistant from the couch: dashboards, lights, climate, cameras, security and Assist, rebuilt natively for the big screen and the Siri Remote.
```

### Description (4000 max)
```
HASS TV Companion brings your Home Assistant smart home to the big screen. It is a native app built for the Siri Remote, so you can check and control your home from the couch without reaching for your phone.

YOUR DASHBOARDS, ON TV
• Your existing Home Assistant dashboards, rendered natively and laid out for a 10-foot, focus-driven interface
• Supports sections, masonry and panel views, badges, themes and wallpapers
• Works with popular community cards such as Mushroom, Bubble Card, button-card and more
• Four text sizes, from Compact to Extra Large

CONTROL EVERYTHING
• Lights: on/off, brightness, color temperature and color
• Climate: target temperature, dual setpoints and HVAC modes
• Covers, locks, alarm panels, fans, media players, scenes, scripts and timers
• History charts for the last 24 hours or 7 days

ROOMS, ENERGY AND SECURITY
• Areas: every room grouped by floor, with temperature, humidity and lights on
• Energy: solar, grid, battery, gas and water usage at a glance
• Security: alarm, locks, garage doors and smoke, CO and leak sensors on one screen

CAMERAS
• Full-screen live view of your Home Assistant cameras
• Multi-camera mosaic layouts and quick switching with the Siri Remote

ASSIST
• Ask your Home Assistant voice assistant questions or give it commands with Siri Remote dictation
• Optional spoken replies

AMBIENT DISPLAY
• A large clock with weather, home status, timers and now playing for when the TV is idle
• Wallpaper or pure-black OLED style

SAFE FOR THE WHOLE HOUSEHOLD
• Guest / view-only mode
• Unlocking, disarming and opening the garage can be blocked, confirmed, or protected with an app passcode
• Your access token is stored only in the Apple TV Keychain

EASY SETUP
• Finds Home Assistant on your network automatically
• Sign in by scanning a QR code with your iPhone, with no typing on the remote
• Multiple servers supported
• Not ready to connect? Try the built-in Sample Home

PRIVATE BY DESIGN
No account, no ads, no tracking, no analytics. The app talks only to your own Home Assistant server.

Requires a Home Assistant server (2024.1 or later recommended).

HASS TV Companion is an independent app. It is not affiliated with or endorsed by Home Assistant, Nabu Casa or the Open Home Foundation.
```
**[YOU]** Check the "2024.1 or later" line against the minimum Home Assistant version you actually support, or delete it.

### Keywords (100 max, 98 used)
```
home assistant,hass,smart home,home automation,lights,thermostat,dashboard,lovelace,security,energy
```

### URLs
- Support URL: **[YOU]** required (a page with your contact, e.g. `https://delattre.me/hatv`, or the GitHub repo's issues page if it's public)
- Marketing URL: optional

### Build
- Select the build uploaded from Xcode (3.0 / 1). Archive the **HATV** scheme in Release and upload with Xcode Organizer.
- Export compliance: Info.plist already sets `ITSAppUsesNonExemptEncryption = NO`, so no questions.

### General App Information
- Copyright: `2026 Eric Delattre`
- Routing app coverage file: none
- Version: `3.0` (fine for a first release; use 1.0 if you want the store to start at 1.0)

### App Review Information
- Sign-in required: **unchecked** (Sample Home demo covers review)
- Contact: Eric Delattre · phone **[YOU]** · `support@delattre.me`
- Notes:
```
HASS TV Companion is a client for Home Assistant, a free, self-hosted home automation server that people run on their own home network. There is no account with us and no sign-in to any service we operate.

To review without a server: on first launch, choose "Try Sample Home" on the welcome screen. This loads a built-in demo home with lights, thermostats, covers, locks, an alarm panel, media players, sensors and weather, so the main tabs (Dashboards, Areas, Security, Energy, Assist, Settings) can all be used. Long-press any tile and choose "More Info" for detailed controls. Settings > Ambient & Top Shelf > Full Screen shows the ambient display. To leave demo mode, go to Settings > General > Exit & Connect Server.

Live camera streams and the Top Shelf cards need a real server and are not part of the demo.

Camera and microphone usage descriptions are declared only because the bundled WebRTC framework (used to play the user's camera streams) contains that code. The app never uses the camera or microphone.
```

### Version Release
- Recommended: "Manually release this version", so you control launch day after approval.

---

## 5. Before you press "Submit for Review"
- [ ] Fix the Security tab PIN-pad overlap at 4K (see 05-security.png), or drop that screenshot
- [ ] Privacy Policy URL and Support URL are live
- [ ] Price chosen
- [ ] Release build uploaded and processed, then selected on the version page
- [ ] Any open Guideline 2.1 TestFlight message has been answered (`review-reply-guideline-2.1.md`)

---

## 6. Short privacy policy text (if you need a page)
```
HASS TV Companion Privacy Policy

HASS TV Companion does not collect, store or share any personal data. There is no account, no advertising, no analytics and no tracking.

The app connects only to the Home Assistant server you choose. Your server address and access token are stored on your Apple TV in the system Keychain and are sent only to that server. Home data shown in the app comes from your server and stays between your Apple TV and your server.

If a dashboard contains a weather radar card, the app downloads anonymous radar map images from RainViewer (rainviewer.com). No identifier or personal data is sent with these requests.

Contact: support@delattre.me
```
