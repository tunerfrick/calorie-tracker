# Calorie Tracker

iPhone app (SwiftUI, iOS 18+). Photograph a meal to estimate its calories and macros, and see steps, activity, workouts and sleep from Apple Health, including everything an Apple Watch syncs there.

- `CalorieTracker/Core`: Apple and Claude photo estimates, Health reading, sleep totals, Keychain, saved meals
- `CalorieTracker/Views`: Today, Trends, Settings, meal editor

## Status
Early version. It builds, and the sleep totals and estimate parsing have been tested, but it has not been run on an iPhone yet. Claude estimates have not been tested against the live API. Photo estimates are approximate and are not medical advice.

## Run on an iPhone
1. Open `CalorieTracker.xcodeproj` in Xcode.
2. Xcode > Settings > Accounts: add your Apple ID.
3. Select the CalorieTracker target > Signing & Capabilities > choose your team. If the bundle ID is taken, change it.
4. Plug in the iPhone, turn on Developer Mode (Settings > Privacy & Security), pick it as the destination and press Run.
5. In the app: Today > Connect Apple Health.

## Photo estimates
Apple's on-device AI is the default: free, offline, no key. It needs iOS 27 and an iPhone with Apple Intelligence turned on. To use Claude instead, choose it in the app's Settings and paste an API key.

A Claude key is stored in the phone's Keychain. That is fine for personal use. Before giving the app to anyone else, move the Claude call to a server so the key never ships with it.
