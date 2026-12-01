# Contributing

Thanks for helping. You do not need to write code to help a lot.

## Without code

- **Report a bug:** [open an issue](../../issues/new/choose) and pick "Bug report". Say which watch you have and what you pressed.
- **Tell us how it runs on your watch:** pick "Watch test report". This is the fastest way to confirm a model works for real.
- **Rep counts look wrong?** Pick "Counting problem" and tell us what you actually did (for example "20 burpees, counted 14").
- **Share recordings:** see [DATA.md](DATA.md). Never attach workout files to issues; they contain personal details.

## With code

### Layout

```
recorder/          the watch app (Monkey C)
  source/          app code and unit tests (Tests*.mc)
  build_all.sh     build one .prg per watch into recorder/bin/devices/
  test_device.sh   run every unit test in the simulator for the watches you name
upload/            the recording-sharing page (browser strips the file; Cloudflare Pages + KV)
lab/               Python tools for looking at recordings and tuning the rep counter
sync/              optional: pull your own data with Garmin's Personal API key
tools/             optional: tiny USB file tool for watches on macOS (libmtp)
```

### Set up

1. Install the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/) with Garmin's SDK Manager, and download the devices you want to build for.
2. Install Java 17 (for example `brew install openjdk@17`).
3. Make your own developer key (one time):
   ```
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
   ```
   Keep it out of the repo (`*.der` and `*.pem` are ignored).
4. Point the scripts at your SDK and key:
   ```
   export SDK_DIR="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/<your sdk folder>"
   export KEY=/path/to/developer_key.der
   ```

### Build and test

```
cd recorder
./build_all.sh fr265               # one watch
./build_all.sh                     # every watch in manifest.xml
./test_device.sh marqathlete fr265 venu2 instinct2
```

`test_device.sh` runs every unit test, including:

- **testEveryScreenFits**: draws every screen (all exercises, all race steps, partner, done, paused, finished) at that watch's real size and fails if any line does not fit. Run it on at least one round, one square and one Instinct-style watch before opening a pull request that touches the screen.
- **testReal...MatchesMac**: feeds real recorded wrist data into the watch's counter and checks it matches `lab/counter_sim.py`.

### Rules that keep everyone's data usable

- **Never renumber station codes or FIT field numbers.** They are stored inside every saved recording. Only add new ones at the end (`Stations.mc`, `Recorder.mc`).
- **Rep counter changes need real recordings.** Check a change with `lab/counter_sim.py` on real files, keep `PARAMS` there identical to `Stations.counterParams()`, and say in your pull request which recordings you checked and what the counts were before and after.
- **Screen text must fit every watch.** Use `UiKit.band()` (it picks the biggest font that fits) and run the layout test.
- **No trademarks in names or on screens** (race brands, machine brands). Describe the format instead.
- **Plain words on screen.** Short, capitalised, no jargon.

### Pull requests

1. Fork the repo and make a branch.
2. Keep each pull request to one change.
3. Fill in the pull request checklist.
4. The maintainer reviews every pull request before it goes in. Nothing reaches users without that review.

## Looking at recordings

```
python -m venv .venv && .venv/bin/pip install -r lab/requirements.txt
.venv/bin/python lab/inspect_fit.py my_session.fit          # laps, labels, heart rate
.venv/bin/python lab/windows.py my_session.fit               # movement and rhythm every 15 s
.venv/bin/python lab/counter_sim.py my_session.fit --station burpee
```

## The upload page

```
cd upload
npm install
npm run dev                                   # page on http://localhost:8788, local storage
node test/strip.test.mjs my_session.fit       # nothing personal may survive stripping
node test/browser.test.mjs http://localhost:8788/ my_session.fit   # full flow in headless Chrome
```

Any change to what gets sent must update `src/strip.js` (both `stripFit` and `validateMeta`), `DATA.md` and the page text together.
