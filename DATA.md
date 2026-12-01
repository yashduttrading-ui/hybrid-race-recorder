# Sharing your recordings

> **Status: the upload page is built and tested but not switched on yet.** This page sets out exactly how it works so you can check it first. Until it is live, please do not send files anywhere, including GitHub issues.

## Why

Hybrid Race Recorder saves raw wrist motion with every session, along with the station you were on. Recordings from many people, watches and fitness levels are what it needs to:

- recognise each station automatically, without button presses,
- count reps and estimate distances more accurately,
- calibrate for different watch models.

## What you would share

Only recordings made with Hybrid Race Recorder (`.fit` files, or the `.zip` Garmin Connect exports). Anything else is skipped.

**Your file is opened and stripped in your own browser.** The original file never leaves your device. The page builds a new, small record from a fixed list of fields and sends only that. The code is in [`upload/src/strip.js`](upload/src/strip.js), and the server checks every upload against the same list before storing it.

**Never sent:**

- your Garmin profile: weight, height, age, sex, resting heart rate, heart-rate zones
- your watch's serial number and any device or account IDs
- the date and time of the workout (only times counted from the start are kept)
- location, file names, calories, altitude, temperature

**Sent:**

- wrist acceleration
- heart rate
- the stations you labelled, laps, reps and timings
- the watch model (needed to calibrate)

**Optional, only if you choose to add it:** your height band (for step length) and which wrist you wear the watch on.

**Stored alongside:** the day you uploaded, your consent choice, and nothing else. No account, no email, no network address, no browser details. To stop abuse, the server keeps a one-way scrambled counter per network address for 24 hours; it is not linked to recordings and then expires.

## Your two choices

When you upload, you pick one:

1. **Improve the app only.** Your recording is used to tune and train the app. It is never published.
2. **Also add it to the open dataset.** Your stripped recording is also published in a free public dataset under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), so researchers and other developers can use it.

Heart rate and movement count as health data, so both choices are opt-in only, and you must be 18 or older.

## Deleting your data

Every upload gives you a **delete code**, shown once. Because nothing identifies you, it is the only way to find your recordings, so keep it. Enter it on the upload page at any time and your files are deleted. If you chose the open dataset, your files are left out of every future release. Copies people downloaded from earlier releases cannot be recalled, which is why that choice is separate.

## Who runs it

The project maintainer. Files are stored with Cloudflare. The page and server code are in [`upload/`](upload/). Questions: [open an issue](../../issues/new/choose) (never attach files).
