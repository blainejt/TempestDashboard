---
layout: default
title: Report a problem or idea
---
<!-- FB Changed (20261223): created this page from the current app help and README report section so the GitHub Pages guide covers the report window and saved error reports. -->
# Report a problem or idea

The first block in Settings is **Report a problem or idea**. Press the button to open one window for a **Bug**, a **Change request** or a **New feature**. Pick the type, type a short title and the details.

**What will be posted** shows the exact text that goes to GitHub. **Copy report** copies that text to the clipboard. **Open GitHub issue** opens a new issue on GitHub in your browser.

The app never posts by itself. GitHub opens in the browser and the issue is public: anyone can read it. Check the title and the preview before you press the GitHub submit button.

## What the report includes

A report holds your title and details, the app version, build, release date and commit, the platform (Windows, Linux PC, Raspberry Pi or Android), the operating system version and the screen size. On a Raspberry Pi it also adds the Raspberry Pi model.

It never includes the WeatherFlow token, the OpenAQ key, the station number, your location, saved layouts or themes, or the home folder part of file paths. Saved token and key values, secret values in links, Bearer values, home folder paths and a station number in text are masked before the preview, copy or save.

## Saved error reports

When the app hits an error, it saves a local error report on this device in `userdata/reports`. The report holds the error text, the stack trace, the app facts and recent log lines.

<!-- FB Changed (20261230): the saved error report now includes the masked Data status summary. -->
A saved error report also includes the masked **Data status** summary.

Settings shows the saved error at the top with **Open report** and **Delete**. **Open report** fills the report window as a **Bug** with the error text and the recent log lines; you can edit all of it before you post. The app keeps at most 20 saved reports and removes the oldest. Nothing is sent until you press **Open GitHub issue** and then submit the issue on GitHub.

If the browser does not open, the window shows a message and you can press **Copy report**. If the web link is too long, the app opens the new issue page, copies the report and asks you to paste it.

See also [Troubleshooting](Troubleshooting.html) and [First-time setup](First-time-setup.html) for where the app keeps its files.
