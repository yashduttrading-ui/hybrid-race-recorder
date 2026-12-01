# Sharing your recordings

> **Status: the upload page is not live yet.** This page sets out how it will work so you can check it first. Until then, please do not send files anywhere, including GitHub issues.

## Why

Hybrid Race Recorder saves raw wrist motion with every session, along with the station you were on. Recordings from many people, watches and fitness levels are what it needs to:

- recognise each station automatically, without button presses,
- count reps and estimate distances more accurately,
- calibrate for different watch models.

## What you would share

Only recordings made with Hybrid Race Recorder (`.fit` files). The upload page will reject anything else.

**Removed before anything is stored:**

- your Garmin profile: weight, height, age, sex, resting heart rate, heart-rate zones
- your watch's serial number and any device or account IDs
- the real date and time (each file is moved to a random date; durations stay the same)
- any location data (the app does not record GPS, but files are checked anyway)

**Kept:**

- wrist acceleration
- heart rate
- the stations you labelled, laps, reps and timings
- the watch model (needed to calibrate)

**Optional, only if you choose to add it:** your height band (for step length) and which wrist you wear the watch on.

## Your two choices

When you upload, you pick one:

1. **Improve the app only.** Your recording is used to tune and train the app. It is never published.
2. **Also add it to the open dataset.** Your stripped recording is also published in a free public dataset under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), so researchers and other developers can use it.

Heart rate and movement count as health data, so both choices are opt-in only, and you must be 18 or older.

## Deleting your data

Every upload gives you a **delete code**. Enter it on the upload page at any time and your files are deleted. If you chose the open dataset, your files are left out of every future release. Copies people downloaded from earlier releases cannot be recalled, which is why that choice is separate.

## Who runs it

The project maintainer. Files will be stored with Cloudflare. Questions: [open an issue](../../issues/new/choose) (never attach files).
