# Hybrid Race Recorder

A free, open-source Garmin watch app for hybrid fitness racing (8 x 1 km runs, each followed by a workout station) and for the training that goes with it.

It times every run and station, counts your reps live from your wrist, buzzes when it thinks you have finished, and saves the raw wrist motion so the app can learn to recognise stations by itself.

> **Early version.** Tested in the Garmin simulator on 21 watch models covering every screen type, and on real training sessions on one watch (MARQ, Gen 1). The break timing added in v0.3 has not been used in a real gym yet. Expect rough edges and please [report them](../../issues/new/choose).

Not affiliated with, endorsed by or connected to HYROX or Upsolut Sports. HYROX is their trademark and is mentioned here only to describe the race format the app follows.

## Two modes

**Training.** Tick the exercises you are doing today: the 8 race stations plus 12 gym exercises (squats, deadlift, thrusters, kettlebell swings, box jumps, push-ups, pull-ups, core, bike, stairs, jump rope, rest). The screen shows your live count: km for runs, reps, or strokes. When you finish an exercise, press START: a break clock starts, and it stops when you pick the next exercise. At the end the watch shows your total, exercise and break time, so you can see how much time goes between stations. The whole session is one activity; saving always asks "Save whole workout?" first.

**Race.** Choose Singles or Doubles, press start, and the app walks you through the race order with one press per step:

Run 1, Ski, Run 2, Sled Push, Run 3, Sled Pull, Run 4, Burpee Broad Jumps, Run 5, Row, Run 6, Farmers Carry, Run 7, Sandbag Lunges, Run 8, Wall Balls, finish.

In Doubles, press one button when your partner takes over a station and again when you are back on. The app then knows who did what.

Every recording saves to Garmin Connect as a normal activity, with one lap per run, station or break.

## How it knows you are done (and the limits)

The watch only has your wrist to go on, and races are indoors, so there is no GPS. Here is what it can and cannot tell:

| Step | How the watch judges it |
|---|---|
| Runs (1 km) | Counts steps and multiplies by your step length from your Garmin profile |
| Burpee broad jumps (80 m) | Counts reps x 1.75 m per jump (a starting guess) |
| Sandbag lunges (100 m) | Counts reps x 1.0 m per lunge (tuned on 40 m and 80 m walks) |
| Farmers carry (200 m) | Rough: your arms barely move while carrying |
| Wall balls (100 reps) | Counts reps (not yet checked on real wall balls) |
| Ski and Row | Counts strokes; the machine's own screen tells you when you're done |
| Sled push and pull | Timer only; a wrist cannot measure a sled |

When the estimate reaches the target, the watch buzzes three times and shows DONE. You still press the button to move on, so a wrong guess never skips a station. In Doubles only the runs buzz, because the watch cannot see your partner's reps.

These guesses get better as more people share recordings (see below).

## Supported watches

134 Garmin watches with Connect IQ 3.0 or newer, including Forerunner, fenix, epix, Enduro, Instinct, Venu, vivoactive, MARQ, Descent, D2 and Approach models. See **[DEVICES.md](DEVICES.md)** for the full list and which file to download.

## Install (early version, needs a computer)

Until the app is on the Garmin Connect IQ Store:

1. Find your watch in [DEVICES.md](DEVICES.md) and download that file (for example `fr265.prg`) from the latest [release](../../releases).
2. Plug your watch into a computer with its charging cable.
   - **Windows:** the watch opens as a drive.
   - **Mac:** install the free [OpenMTP](https://openmtp.ganeshrvel.com/) app to see the watch's files.
3. Copy the file into the `GARMIN/Apps` folder on the watch.
4. Unplug the watch. **Hybrid Race Recorder** appears in its list of apps.

## Buttons

| What | 5-button watches | Touch watches (Venu, vivoactive) |
|---|---|---|
| Start. Training: done with this exercise, start a break; during a break: next exercise / finish. Race: pause menu | START | Top button or tap |
| Next step (Race) / switch exercise with no break (Training) | BACK | Back button or swipe right |
| Set up the mode (exercises, or Singles / Doubles) | UP | Swipe down |
| Switch Training / Race (before starting) | DOWN | Swipe up |
| Partner working (Doubles race, at a station) | DOWN | Swipe up |
| Fix a mistake: back one step, skip ahead, fix a label | Hold UP | Your watch's menu long-press (varies by model) |

The ready screen always shows the right names for your watch.

## Share your recordings (help it learn)

The app saves raw wrist motion with every session. With labelled sessions from many people and many watches, it can learn to recognise each station automatically and count reps more accurately for everyone.

**Share a recording: https://hybrid-race-recorder.pages.dev**

Your file is stripped in your own browser before anything is sent: no weight, height, age, serial number, date or location leaves your device. You choose whether it is used only to improve the app or also added to a free open dataset, and you get a code to delete it at any time. [DATA.md](DATA.md) has the full details.

**Please do not attach workout files to GitHub issues**: the original files contain personal details.

## Contributing

Bug reports, watch test reports, rep-counting fixes and new features are all welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

Code: [MIT](LICENSE). Shared recordings that people choose to make public: CC BY 4.0 (see [DATA.md](DATA.md)).
