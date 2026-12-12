# Recorder – the iPhone app

A real iPhone app for recording meetings. Unlike the web version, it **keeps recording when the screen is locked** or the phone is in your pocket. A phone call pauses it, and it carries on by itself when the call ends.

- **Record**: big red button, pause, bookmarks and notes. When you stop, it stays on this screen and shows "Saved".
- **Meetings**: play back, a transcript made on the phone (tap a line to play from there), notes, **Save to Notes**, delete. **Save all to Notes** is at the top.
- **Settings**: automatic transcript on or off, and the language (English UK/US, Hebrew).
- Recordings stay on the iPhone. They are also in the **Files** app under *On My iPhone › Recorder › Recordings*.

## Putting it on your iPhone (free, with a Mac)

You need: a Mac, a USB cable for the iPhone, and your Apple ID. Allow about 30 minutes the first time, mostly downloading Xcode.

**Once only**
1. On the Mac, install **Xcode** from the Mac App Store (free, large download). Open it once and let it finish installing.
2. Get this project: on GitHub, open the repository, click the green **Code** button → **Download ZIP**, then double-click the ZIP in Downloads.
3. Open the folder, then `ios`, and double-click **MeetingRecorder.xcodeproj**. Xcode opens it.
4. In Xcode's menu: **Xcode → Settings → Accounts**, click **+**, choose **Apple ID** and sign in.
5. In the left column, click the blue **MeetingRecorder** icon at the top, then **Signing & Capabilities**. Under **Team**, choose *your name (Personal Team)*.
   - If it shows a red error about the bundle identifier, change **Bundle Identifier** to something unique, such as `uk.co.allinside.recorder.yourname`.
6. On the iPhone: **Settings → Privacy & Security → Developer Mode → On**, then let it restart. (This option only appears after the iPhone has been plugged into the Mac with Xcode open.)

**Install**
7. Plug the iPhone into the Mac. Unlock it, and tap **Trust** if it asks.
8. At the top of Xcode, click the device name next to ▶ and choose your iPhone.
9. Press **▶** (Run). The first time takes a few minutes.
10. On the iPhone, the first time only: **Settings → General → VPN & Device Management**, tap your Apple ID, then **Trust**. Now open **Recorder**.

**Every 7 days**
With a free Apple ID, Apple stops the app working after 7 days. Plug the iPhone in, open the project in Xcode and press ▶ again (about a minute). **Your recordings are kept.** A paid Apple developer account ($99 a year) makes it last a year instead.

## First use
- Allow the microphone and speech recognition when asked.
- Make a 10-second test recording, lock the screen for a bit while still talking, then stop and play it back.
- Tell people in the meeting that you are recording.
