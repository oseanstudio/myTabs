# myTabs setup

Open the [universal macOS DMG](https://github.com/oseanstudio/myTabs/releases/latest/download/myTabs-macOS-Universal.dmg) and drag myTabs to Applications. Use macOS 13 or later on Apple Silicon or Intel. The app is ad-hoc signed, so macOS may ask you to approve the first launch in Privacy & Security. [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445)

Open myTabs from Applications once. The app registers for launch at login so it can receive links whenever you are signed in. Use its menu bar controls to check for updates or turn off launch at login. macOS may ask you to approve iCloud Drive access for the shortcut queue.

If you used the original TabHop build, quit it and replace it with myTabs. Your existing Shortcut and processed-link history use the same locations.

## Set up the iPhone shortcut

1. In Shortcuts, create a shortcut named **myTabs**.
2. Enable **Show in Share Sheet** and accept URLs and Safari web pages.
3. Add **Get URLs from Input** and **Get Name** for the shared item.
4. Combine the current date formatted as a Unix timestamp, the URL, and its name in a Text action. Use the format `timestamp|url|title`.
5. Append the text and a final newline to `Shortcuts/TabHop/queue.txt` in iCloud Drive. This path also works with an existing TabHop shortcut.

To send a link, choose **Share → myTabs** on the iPhone. The Mac opens it in your default browser once iCloud Drive delivers the queue change. Links received while an installed Mac is offline can be opened the next time it runs. A fresh install treats an existing queue as history to avoid opening it all at once.

Use **Check Inbox Now** to rescan the file or **Pause myTabs** to hold deliveries until you resume. myTabs remembers delivered links on the Mac and reads the shared queue without rewriting it. The menu keeps the most recent deliveries across restarts.

## Build from source

Run `bash Scripts/build-app.sh` to build the app or `bash Scripts/build-release.sh` for the universal DMG. GitHub Actions builds both architectures and publishes the DMG for version tags.
