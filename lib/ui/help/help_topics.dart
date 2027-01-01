// Tempest Console
// FB Changed (20261215): created this file. It holds the help text for the
// settings dialog, the layout editor and every tile type. The help window
// widget in help_window.dart shows these topics.

/// One help topic: a short title and the help text.
class HelpTopic {
  const HelpTopic({required this.title, required this.body});

  final String title;
  final String body;
}

/// All help topics. Every settings section, the theme share, the layout
/// editor and every tile type in the picker has a topic here.
const Map<String, HelpTopic> helpTopics = <String, HelpTopic>{
  // FB Changed (20261215): settings topics.
  'settings': HelpTopic(
    title: 'Settings',
    // FB Changed (20261221): the help names the new About and credits area.
    // The old body lines are kept, commented, for history.
    // body: 'Settings holds the station, the saved keys, units, rain source, '
    //     'time and date, theme and layout, loops and image sources, theme '
    //     'share, source health and the config folder.\n\n'
    // FB Changed (20261222): the help names the new Location section. The old
    // body line is kept, commented, for history.
    // body: 'Settings holds the station, the saved keys, units, rain source, '
    body: 'Settings holds the station, the location, the saved keys, units, '
        'rain source, '
        'time and date, theme and layout, loops and image sources, theme '
        'share, source health, the config folder, updates, about and '
        'credits, and licenses.\n\n'
        'A change takes effect after you press "Save and close". The X at the '
        'top asks before it closes if a change is not saved.\n\n'
        'Press the i button near any part of the dialog for help on that '
        // FB Changed (20261221): the settings help names the new report block
        // at the top of Settings. The old lines are kept, commented, for
        // history.
        // 'part. The help window stays open while you edit.',
        'part. The help window stays open while you edit.\n\n'
        // FB Changed (20261225): the help names the gear menu and What's new.
        // The old lines are kept, commented, for history.
        // 'The top of Settings has Report a problem or idea for bugs, change '
        // 'requests and new features.',
        'The top of Settings has Report a problem or idea for bugs, change '
        'requests and new features.\n\n'
        // FB Changed (20261227): the top bar menu button now shows a
        // hamburger menu icon with three lines. The old lines are kept,
        // commented, for history.
        // 'The gear button in the top bar opens a menu with Settings, About and '
        // 'What\'s new. What\'s new opens a dialog with the changes in every '
        // 'version, newest first, and it also opens by itself on the first start '
        // 'of a new version.',
        // FB Changed (20261228): the menu now holds Settings, Layout editor,
        // What's new and About last. The old lines are kept, commented, for
        // history.
        // 'The menu button in the top bar has three lines and opens a menu with '
        // 'Settings, About and What\'s new. What\'s new opens a dialog with the '
        // 'changes in every version, newest first, and it also opens by itself on '
        // 'the first start of a new version.',
        // FB Changed (20261230): the menu now lists Check for updates after
        // Layout editor. The old lines are kept, commented, for history.
        // 'The menu button in the top bar has three lines and opens a menu with '
        // 'Settings, Layout editor, What\'s new and About. About is last. '
        // 'What\'s new opens a dialog with the changes in every version, newest '
        // 'first, and it also opens by itself on the first start of a new '
        // 'version.',
        // FB Changed (20261230): Exit is now at the bottom of the menu after
        // About, so a full screen kiosk can close the app. The old lines are
        // kept, commented, for history.
        // 'The menu button in the top bar has three lines and opens a menu with '
        // 'Settings, Layout editor, Check for updates, What\'s new and About. '
        // 'About is last. Check for updates runs an update check now, like the '
        // 'button in Settings. What\'s new opens a dialog with the changes in '
        // 'every version, newest first, and it also opens by itself on the first '
        // 'start of a new version.',
        // FB Changed (20261230): a normal desktop window now has a Maximize
        // window or Restore window item above Exit. The old lines are kept,
        // commented, for history.
        // 'The menu button in the top bar has three lines and opens a menu with '
        // 'Settings, Layout editor, Check for updates, What\'s new, About and '
        // 'Exit. Exit is last and closes the app. Check for updates runs an '
        // 'update check now, like the button in Settings. What\'s new opens a '
        // 'dialog with the changes in every version, newest first, and it also '
        // 'opens by itself on the first start of a new version.',
        // FB Changed (20261231): the window options moved into a Window size
        // submenu on Linux and the Raspberry Pi. Windows keeps them in the
        // window caption. The old lines are kept, commented, for history.
        // 'The menu button in the top bar has three lines and opens a menu with '
        // 'Settings, Layout editor, Check for updates, What\'s new, About and '
        // 'Exit. Exit is last and closes the app. In a normal window on Windows '
        // 'and Linux, Maximize window sits above Exit, and Restore window shows '
        // 'while the window is maximized. Check for updates runs an update check '
        // 'now, like the button in Settings. What\'s new opens a dialog with the '
        // 'changes in every version, newest first, and it also opens by itself '
        // 'on the first start of a new version.',
        'The menu button in the top bar has three lines and opens a menu with '
        'Settings, Layout editor, Check for updates, What\'s new, About and '
        'Exit. Exit is last and closes the app. On Linux and the Raspberry Pi, '
        'a normal window also has a Window size submenu with Maximize, '
        'Minimize and Restore. Windows has these controls in the window '
        'caption, so its menu does not repeat them. Check for updates runs an '
        'update check now, like the button in Settings. What\'s new opens a '
        'dialog with the changes in every version, newest first, and it also '
        // FB Changed (20261231): the paragraph continues with the remembered
        // window state below, so the old closing line with its comma is kept,
        // commented, for history.
        // 'opens by itself on the first start of a new version.',
        'opens by itself on the first start of a new version.'
        // FB Changed (20261231): the app now remembers the normal window size
        // and the maximized state. These lines are new.
        ' The app remembers the normal window size and whether the window was '
        'maximized, so the next start opens the same way. A Start full screen '
        'choice still opens full screen.',
  ),
  // FB Changed (20261221): help for the report block and the report window.
  'report': HelpTopic(
    title: 'Report a problem or idea',
    body: 'The top of Settings has the report block. Press Report a problem '
        'or idea to open one window for bug reports, change requests and new '
        'feature ideas.\n\n'
        'Pick a type, type a short title and the details. What will be posted '
        'shows the exact text that goes to GitHub. Copy report copies that '
        'text. Open GitHub issue opens a new issue on GitHub in your browser. '
        'The app does not post by itself: the issue is public, you check the '
        'text and press the GitHub submit button.\n\n'
        'A report holds your title and details, the app version, build, '
        'release date and commit, the platform (Windows, Linux PC, Raspberry '
        'Pi or Android), the operating system version and the screen size. On '
        'a Raspberry Pi it also adds the Raspberry Pi model. The WeatherFlow '
        'token, the OpenAQ key, the station number, your location, saved '
        'layouts and themes, and the home folder part of file paths are never '
        'included. Saved token and key values, link secrets, Bearer values, '
        'home folder paths and a station number in text are masked before the '
        'preview, copy or save.\n\n'
        'When the app hits an error, it saves a local error report in the '
        'reports folder under userdata. The report holds the error text, the '
        'stack trace, the app facts and the recent log lines. Settings shows '
        'the saved error at the top with Open report and Delete. Open report '
        'fills the window as a Bug; you can edit all of it. The app keeps at '
        'most 20 saved reports and removes the oldest. Nothing is sent until '
        'you press Open GitHub issue and submit the issue on GitHub.\n\n'
        // FB Changed (20261230): the report help now names the masked Data
        // status summary saved with an error report. The old lines are kept,
        // commented, for history.
        // 'If the browser does not open, the window shows a message and you can '
        // 'press Copy report. If the web link is too long, the app opens the '
        // 'new issue page, copies the report and asks you to paste it.',
        'If the browser does not open, the window shows a message and you can '
        'press Copy report. If the web link is too long, the app opens the '
        'new issue page, copies the report and asks you to paste it.\n\n'
        'A saved error report also holds the masked Data status summary.',
  ),
  'station': HelpTopic(
    title: 'Weather stations',
    // FB Changed (20261226): the section now adds weather station accounts
    // instead of one typed station number. The old body is kept, commented,
    // for history.
    /*
    body: 'Station number: the numeric ID of your WeatherFlow station, shown '
        'in your WeatherFlow Tempest account.\n\n'
        'WeatherFlow token: a personal access token from your WeatherFlow '
        'account. The app needs it for live data from your station. Without '
        'a token, live data stops.\n\n'
        'Both values stay on this device. They are never written to the log. '
        'Use the eye button to show or hide a key, and the copy button to '
        'copy it. "Forget saved token" deletes the token from this device. '
        'To revoke it everywhere, remove it in your WeatherFlow account.\n\n'
        'When the Location fields are empty, the station lookup fills them '
        'with the station latitude and longitude.',
    */
    body: 'Add a weather station account: press Add weather station, pick the '
        'brand and the model (Tempest Home or Tempest One), type a name and '
        'the API token for that model. The app reads the station list from the '
        'official API of that model and lists the stations under Weather '
        'stations. You can add several accounts with different tokens.\n\n'
        'The token stays on this device and is never written to the log. '
        '"WeatherFlow rejected the token" means the account did not accept '
        'it: make a new token in your WeatherFlow account and edit the '
        'account to paste it. Removing an account clears its saved token and '
        'leaves its tiles asking for a station.\n\n'
        // FB Changed (20261226): mention the station shortcut under Default
        // location. The old final lines are kept, commented, for history.
        // 'Pick the station for each Tempest tile in the layout editor. The '
        // 'tile setup lists the stations from every saved account.',
        // FB Changed (20261228): the station name now shows in the heading of
        // each Tempest station tile. The old lines are kept, commented, for
        // history.
        // 'Pick the station for each Tempest tile in the layout editor. The '
        // 'tile setup lists the stations from every saved account. Under '
        // 'Default location in Settings, pick Use station location to copy a '
        // 'station point into the latitude and longitude fields.',
        'Pick the station for each Tempest tile in the layout editor. The '
        'tile setup lists the stations from every saved account. On the '
        'dashboard, a Tempest tile heading adds the station name after its '
        'title, as in Temperature - Blaineland, so the page shows which '
        'station each tile uses. Under Default location in Settings, pick Use '
        'station location to copy a station point into the latitude and '
        'longitude fields.',
  ),
  // FB Changed (20261222): help for the new Location section.
  'location': HelpTopic(
    title: 'Location',
    // FB Changed (20261226): the location is now the default point, and every
    // location tile can set its own point, saved location or station point.
    // The old body is kept, commented, for history.
    /*
    body: 'Latitude and Longitude place the tiles that do not need a Tempest '
        'station: alerts, radar, local radar, satellite, sun, moon, ISS, '
        'tropical storms and air quality.\n\n'
        'Type decimal degrees: latitude from -90 to 90 and longitude from -180 '
        'to 180. South and west are negative. Leave both fields empty to clear '
        'the location.\n\n'
        'To get the numbers, open Google Maps at maps.google.com or Bing '
        'Maps at maps.bing.com. Both work the same way. Go to the place on '
        'the map. Right-click the map at that place. At the top of the menu, '
        'click the latitude and longitude numbers. They look like this: '
        '35.472883, -97.516913. On Google Maps the numbers are the first '
        'option. On Bing Maps the numbers are the second option. The numbers '
        'are copied to your clipboard. Paste them into the Latitude and '
        'Longitude fields: the first number is Latitude and the second '
        'number is Longitude.\n\n'
        'When you add a Tempest station and these fields are empty, the station '
        'lookup fills them in. A location you typed stays. When the fields are '
        'empty, the app uses the station location instead.\n\n'
        'The Air quality tile also needs the OpenAQ key. The station tiles '
        '(temperature, wind, rain, pressure, lightning and forecast) need a '
        'Tempest station, and say "Needs a Tempest station" when it is not '
        'set. Remove tiles you do not need in the layout editor.',
    */
    body: 'The default location is the latitude and longitude in Settings. '
        'It is used by location tiles that do not set their own point: '
        'alerts, radar, local radar, satellite, sun, moon, ISS, tropical '
        'storms, Santa, air quality and the Open-Meteo forecast.\n\n'
        'Each location tile can set its own latitude and longitude in the '
        'layout editor. Pick Use station location to copy a saved station '
        'point, or pick a named saved location. Type a name in Save as and '
        'press Save to keep a point for later tiles; a saved location can be '
        'removed with its bin button. Clear both fields to fall back to the '
        'default location. A tile without any point says Set a location on '
        'this tile.\n\n'
        'Type decimal degrees: latitude from -90 to 90 and longitude from -180 '
        'to 180. South and west are negative. To get the numbers, open Google '
        // FB Changed (20261226): mention the station shortcut under Default
        // location. The old final lines are kept, commented, for history.
        // 'Maps or Bing Maps, right-click the place and click the latitude and '
        // 'longitude numbers, then paste them in.',
        'Maps or Bing Maps, right-click the place and click the latitude and '
        'longitude numbers, then paste them in. Under Default location, pick '
        'Use station location to copy a saved station point into the fields, '
        'then press Save and close.',
        // FB Changed (20261226): the old body lines below the new body are
        // kept, commented, for history.
        /*
        'Type decimal degrees: latitude from -90 to 90 and longitude from -180 '
        'to 180. South and west are negative. Leave both fields empty to clear '
        'the location.\n\n'
        // FB Changed (20261222): added a paragraph on how to get the latitude
        // and longitude from Google Maps or Bing Maps.
        'To get the numbers, open Google Maps at maps.google.com or Bing '
        'Maps at maps.bing.com. Both work the same way. Go to the place on '
        'the map. Right-click the map at that place. At the top of the menu, '
        'click the latitude and longitude numbers. They look like this: '
        '35.472883, -97.516913. On Google Maps the numbers are the first '
        'option. On Bing Maps the numbers are the second option. The numbers '
        'are copied to your clipboard. Paste them into the Latitude and '
        'Longitude fields: the first number is Latitude and the second '
        'number is Longitude.\n\n'
        'When you add a Tempest station and these fields are empty, the station '
        'lookup fills them in. A location you typed stays. When the fields are '
        'empty, the app uses the station location instead.\n\n'
        'The Air quality tile also needs the OpenAQ key. The station tiles '
        '(temperature, wind, rain, pressure, lightning and forecast) need a '
        // FB Changed (20261222): the help says the station tiles name their
        // need for a station. The old last line is kept, commented, for
        // history.
        // 'Tempest station. Remove tiles you do not need in the layout editor.',
        'Tempest station, and say "Needs a Tempest station" when it is not '
        'set. Remove tiles you do not need in the layout editor.',
        */
  ),
  'airkey': HelpTopic(
    title: 'OpenAQ key (air quality)',
    body: 'The Air quality tile reads the nearest OpenAQ station. OpenAQ '
        'needs a free API key, so the tile needs this key. Every other tile '
        'works without it.\n\n'
        'To get a key, press "Get an OpenAQ key" below the field. It opens '
        'the official OpenAQ sign-up page in your browser:\n'
        'https://explore.openaq.org/register\n\n'
        'After you sign up and verify your email, log in and find the key on '
        'the account page:\n'
        'https://explore.openaq.org/account\n\n'
        'Paste the key in the OpenAQ key field, then press "Save and close". '
        'The key stays on this device and is never written to the log. '
        '"Forget saved OpenAQ key" deletes it.',
  ),
  'units': HelpTopic(
    title: 'Units',
    body: 'These are the default units for the whole app: temperature, wind, '
        'rain and pressure.\n\n'
        'A tile can use its own unit instead. Open the layout editor, find '
        'the tile and use its unit menu. "Profile default" keeps the unit '
        'from this dialog.',
  ),
  'rain': HelpTopic(
    title: 'Rain',
    // FB Changed (20261223): the measured total now comes from the REST
    // forecast, not the WebSocket daily rain field. The old body is kept,
    // commented, for history.
    // body: '"Show nearcast rain" off: the Rain tile shows the rain measured by '
    //     'your station.\n\n'
    //     'On: the Rain tile shows the WeatherFlow nearcast (Rain Check) '
    //     'totals instead.',
    body: '"Show nearcast rain" off: the Rain tile shows the measured REST '
        'forecast rain total. It does not use the WebSocket daily rain value.'
        '\n\n'
        'On: the Rain tile shows the WeatherFlow nearcast (Rain Check) '
        'totals instead.',
  ),
  'time': HelpTopic(
    title: 'Time and date',
    // FB Changed (20261216): the top clock now always shows seconds. The old
    // body is kept, commented, for history.
    // body: 'Clock: 24-hour (13:05) or 12-hour (1:05 PM).\n\n'
    //     'Date: the order of the day, month and year.\n\n'
    //     'The top clock, tile times and update times all follow these two '
    //     'choices.',
    // FB Changed (20261221): the title shows the date, then the time, on one
    // row, and Settings has a Title clock size choice. The old body is kept,
    // commented, for history.
    /*
    body: 'Clock: 24-hour (13:05) or 12-hour (1:05 PM).\n\n'
        'Date: the order of the day, month and year.\n\n'
        'The top clock shows hours, minutes and seconds. It follows the 12 or '
        '24 hour choice. Tile times and update times follow these two choices.',
    */
    // FB Changed (20261221): the Title clock size list now also has smaller
    // sizes, from 8 px to 24 px. The old body is kept, commented, for history.
    /*
    body: 'Clock: 24-hour (13:05) or 12-hour (1:05 PM).\n\n'
        'Date: the order of the day, month and year.\n\n'
        'Title clock size: Normal (16 px), Large (20 px) or Extra large '
        '(24 px). It sets the size of the date and the time in the title bar. '
        'The title shows the date first, then the time, on one row.\n\n'
        'The top clock shows hours, minutes and seconds. It follows the 12 or '
        '24 hour choice. Tile times and update times follow the Clock and '
        'Date choices.',
    */
    body: 'Clock: 24-hour (13:05) or 12-hour (1:05 PM).\n\n'
        'Date: the order of the day, month and year.\n\n'
        'Title clock size: Tiny (8 px), Small (10 px), Compact (12 px), '
        'Medium (14 px), Normal (16 px), Large (20 px) or Extra large '
        '(24 px). Normal is the default. It sets the size of the date and the '
        'time in the title bar. The title shows the date first, then the '
        'time, on one row.\n\n'
        'The top clock shows hours, minutes and seconds. It follows the 12 or '
        '24 hour choice. Tile times and update times follow the Clock and '
        'Date choices.',
  ),
  'theme': HelpTopic(
    title: 'Theme and layout',
    // FB Changed (20261220): the Look and layout section now also holds the
    // Start full screen switch. The old body is kept, commented, for history.
    // body: 'Theme: the colors, corner radius and text sizes of the app. The '
    //     'list holds the built-in themes and every theme you imported. A new '
    //     'theme file placed in the config folder appears in the list after '
    //     'the app reloads it.\n\n'
    //     'Layout: which pages and tiles the dashboard shows. The built-in '
    //     'layouts stay unchanged. A layout saved in the layout editor is a '
    //     'custom layout and appears in this list.',
    body: 'Theme: the colors, corner radius and text sizes of the app. The '
        'list holds the built-in themes and every theme you imported. A new '
        'theme file placed in the config folder appears in the list after '
        'the app reloads it.\n\n'
        'Layout: which pages and tiles the dashboard shows. The built-in '
        'layouts stay unchanged. A layout saved in the layout editor is a '
        'custom layout and appears in this list.\n\n'
        'Start full screen: on opens the app full screen, off opens a normal '
        'window. The full screen button in the top bar switches now and saves '
        // FB Changed (20261220): the old last line is kept, commented, for
        // history. The scroll bar choice follows it.
        // 'the same choice.',
        'the same choice.\n\n'
        'Always show scroll bar: off uses the normal scroll bar that fades in '
        'and out. On keeps a wide scroll bar visible for touch screens. The '
        // FB Changed (20261220): the dashboard footer button switches the same
        // choice. The old last line is kept, commented, for history.
        // 'bar sits beside the tiles and does not cover them.',
        'bar sits beside the tiles and does not cover them.\n\n'
        'The scroll bar button at the bottom right corner of the dashboard '
        'switches the same choice, next to Click to update. The data age is '
        // FB Changed (20261222): old line kept, commented, for history.
        // 'now at the far left of the footer, before the update times.',
        'now at the far left of the footer, before the update times.\n\n'
        // FB Changed (20261222): the help now names the alert ticker switch.
        // FB Changed (20261222): the ticker badge now shows only the total
        // number of alerts. The old wording about type counts is kept,
        // commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. The ticker shows the alert count and the count of each '
        // 'type (warning, watch, advisory and so on). The alerts scroll from '
        // 'newest to oldest. When more than one alert is active, press the '
        // 'ticker to open the full list in a dialog and close it with X. Off '
        // 'hides the ticker and leaves the normal footer. The ticker only shows '
        // 'while alerts are active.',
        // FB Changed (20261222): the help now says the ticker shows the
        // covered area and the dialog shows the area, full warning text and
        // safety steps. The old lines are kept, commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. A small badge shows only the number of alerts. The alerts '
        // 'scroll from newest to oldest. When more than one alert is active, '
        // 'press the ticker to open the full list in a dialog and close it '
        // 'with X. Off hides the ticker and leaves the normal footer. The '
        // 'ticker only shows while alerts are active.',
        // FB Changed (20261222): pressing the ticker with one alert now opens
        // its details. The old lines are kept, commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. A small badge shows only the number of alerts. Each alert '
        // 'in the ticker shows its type, name, covered area and issue time. '
        // 'The alerts scroll from newest to oldest. When more than one alert is '
        // 'active, press the ticker to open the full list in a dialog and '
        // 'close it with X. The dialog shows each alert with its covered area, '
        // 'full warning text and safety steps. Off hides the ticker and leaves '
        // 'the normal footer. The ticker only shows while alerts are active.',
        // FB Changed (20261222): the help now names the ticker close button,
        // the footer alert button and the data status icon. The old lines are
        // kept, commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. A small badge shows only the number of alerts. Each alert '
        // 'in the ticker shows its type, name, covered area and issue time. '
        // 'The alerts scroll from newest to oldest. Press the ticker to open '
        // 'the alert dialog and close it with X. With one alert the dialog '
        // 'shows its details; with more alerts it shows the full list. Each '
        // 'alert shows its covered area, full warning text and safety steps. '
        // 'Off hides the ticker and leaves the normal footer. The ticker only '
        // 'shows while alerts are active.',
        // FB Changed (20261222): the help now says X hides the ticker for this
        // session, the data status icon is display only and the Settings
        // switch Off leaves the normal footer without an alert button. The old
        // lines are kept, commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. A small badge shows only the number of alerts. Each alert '
        // 'in the ticker shows its type, name, covered area and issue time. '
        // 'The alerts scroll from newest to oldest. Press the ticker to open '
        // 'the alert dialog and close it with X. With one alert the dialog '
        // 'shows its details; with more alerts it shows the full list. Each '
        // 'alert shows its covered area, full warning text and safety steps. '
        // 'X on the ticker hides it and returns to the normal footer. A data '
        // 'status icon sits at the left of the ticker: green when data is '
        // 'current, amber when data is stale and red when a source, the '
        // 'internet connection or the Tempest station has an error. Press it '
        // 'to show the full data age and health strip. In the normal footer the '
        // 'icon shows at the left of the age when any source is stale or in '
        // 'error. When alerts are active and the ticker is off, a small alert '
        // 'button in the footer turns the ticker back on. Off hides the ticker '
        // 'and leaves the normal footer. The ticker only shows while alerts are '
        // 'active.',
        // FB Changed (20261226): the ticker now follows Alerts tiles and
        // names locations when alerts come from more than one place. The old
        // lines are kept, commented, for history.
        // 'Show alert ticker: on shows active weather alerts in a scrolling '
        // 'ticker in the footer on every page, even when no Alerts tile is on '
        // 'the page. A small badge shows only the number of alerts. Each alert '
        // 'in the ticker shows its type, name, covered area and issue time. '
        'Show alert ticker: on shows active weather alerts from every Alerts '
        'tile in the current layout in a scrolling ticker in the footer. '
        'Without an Alerts tile the ticker stays hidden. A small badge shows '
        'only the number of alerts. Each alert in the ticker shows its type, '
        'name, covered area and issue time. When Alerts tiles have alerts from '
        'more than one location, each ticker entry starts with the location '
        'name or coordinates. '
        'The alerts scroll from newest to oldest. Press the ticker to open '
        'the alert dialog and close it with X. With one alert the dialog '
        'shows its details; with more alerts it shows the full list. Each '
        // FB Changed (20270101): some alert feeds send no description or
        // instruction, so the wording no longer promises full text or steps.
        // The old line is kept, commented, for history.
        // 'alert shows its covered area, full warning text and safety steps. '
        'alert shows its covered area and any warning text and safety steps '
        'the source provides. '
        'X on the ticker hides it for this session and returns to the normal '
        'footer; a small alert button in the footer turns the ticker back '
        'on. A data status icon sits at the left of the ticker: green when '
        'data is current, amber when data is stale and red when a source, '
        'the internet connection or the Tempest station has an error. Close '
        // FB Changed (20261228): the ticker help now names the Data status
        // dialog that opens from the status icon or a footer source. The old
        // wording is kept, commented, for history.
        // 'the ticker, or read the normal footer, to see every source time and '
        // 'state. In the normal footer the icon shows at the left of the age '
        // 'when any source is stale or in error. Off hides the ticker and '
        'the ticker, or read the normal footer, to see every source time and '
        'state. Press the status icon or a footer source to open the Data '
        'status dialog with the cause of each error or missing data. In the '
        'normal footer the icon shows at the left of the age '
        'when any source is stale or in error. Off hides the ticker and '
        // FB Changed (20261228): the old last line is kept, commented, for
        // history. The local radar alert overlay switch follows it.
        // 'shows while alerts are active.',
        'shows while alerts are active.\n\n'
        // FB Changed (20261228): the help now names the alert count badge, the
        // two alert layer switches and the opacity slider. The old lines are
        // kept, commented, for history.
        // 'Show alerts on local radar: on draws the NWS warning and hazard '
        // 'areas over the local radar for USA locations. Off shows the radar '
        // 'without alert areas.',
        'Show alerts on local radar: on draws the NWS warning and hazard '
        'areas over the local radar for USA locations and shows a count '
        'badge for active alerts. Off shows the radar without alert areas '
        'or a badge.\n\n'
        // FB Changed (20261228): the switch title now says Short-fuse
        // warnings, so the help line matches it. The old lines are kept,
        // commented, for history.
        // 'Warnings: on draws the NWS short-fuse warning areas (tornado, '
        // 'severe thunderstorm, flash flood and special marine warnings). Off '
        // 'hides them.\n\n'
        'Short-fuse warnings: on draws tornado, severe thunderstorm, flash '
        'flood and special marine warning areas. Off hides them.\n\n'
        'Watches and advisories: on draws the NWS watch, advisory and '
        'long-duration hazard areas. Off hides them.\n\n'
        // FB Changed (20261230): alert areas are outlines only now, so the
        // opacity slider sets how strong the outline colors look. The old
        // lines are kept, commented, for history.
        // 'Alert overlay opacity: sets how solid the alert areas look, from '
        // '10% (faint) to 100% (solid).',
        'Alert overlay opacity: sets how strong the alert outline colors '
        'look, from 10% (faint) to 100% (full strength). Alert areas are '
        'outlines only, with no fill, so the radar data stays clear.',
  ),
  'layout': HelpTopic(
    title: 'Layout editor',
    body: '"Open layout editor" opens the editor for the selected layout. It '
        'works on a copy. When you save, the copy becomes your custom layout '
        'and is selected in the Layout list.\n\n'
        'Press the i button in the layout editor for help on its controls and '
        'on each tile type.',
  ),
  'loops': HelpTopic(
    title: 'Loops and image sources',
    body: 'Loop speed: the wait between frames in the radar and satellite '
        'loops. A tile can pick its own loop speed in the layout editor.\n\n'
        'Radar source and Satellite source: "Automatic" picks the source '
        'nearest to your station. A named source uses only that source.\n\n'
        'The source lists come from the JSON files in the config folder.',
  ),
  'themeshare': HelpTopic(
    title: 'Theme share',
    body: 'Copy WX1 code: copies the active theme as a WX1 text code. Send '
        'the code to another person. They paste it and press "Import theme".\n\n'
        'Import JSON file: opens a theme JSON file from your computer and '
        'adds it to the theme list. The file must hold one JSON object with '
        '"schema": "tempest.theme/1", an "id", a "name" and a "tokens" '
        'object. Colors are written as #RRGGBB. The file must not be larger '
        'than 64 KB.\n\n'
        'Import theme: adds the WX1 code pasted in the box to the theme '
        'list.\n\n'
        'An imported theme is saved under a new id if the id is already in '
        'the list, and its name gets "(imported)" or "(copy)". After the '
        'import, pick the theme in the Theme list and press "Save and '
        'close".',
  ),
  'health': HelpTopic(
    title: 'Source health',
    body: 'This list shows the state of every data source after its last '
        'fetch. The state words match the names in this list:\n'
        'ok: the last fetch worked.\n'
        'stale: the data is older than it should be.\n'
        'error: the last fetch failed. The line shows the reason.\n'
        'disabled: the source is off in its JSON file. The status strip at '
        'the bottom of the dashboard says off.\n'
        'unknown: no fetch has finished yet. The status strip says '
        'waiting.\n\n'
        // FB Changed (20261224): the old last line is kept, commented, for
        // history. The new lines join the same body string and explain the
        // local Config files check and its footer error bar.
        // 'The status strip shows the same states in short form.',
        'The status strip shows the same states in short form.\n\n'
        'The Config files entry checks the local layout, theme and source '
        'JSON files. It shows in Source health. The footer hides the entry '
        'when the files load and shows a red error bar across the footer when '
        'a file is wrong.\n\n'
        // FB Changed (20261228): the health help now says that a press on a
        // footer item or the status icon opens the Data status dialog. These
        // lines are new.
        // FB Changed (20261230): the help now names the retry, reconnect,
        // settings and copy actions and the retry lines. The old lines are kept,
        // commented, for history.
        // 'Press the data status icon or a source in the footer to open the '
        // 'Data status dialog. It shows each error, stale or no data cause, '
        // 'with the last good data time.',
        'Press the data status icon or a source in the footer to open the '
        'Data status dialog. It shows each error, stale or no data cause, '
        'with the last good data time.\n\n'
        'A failed or paused source has a Retry now button. The live station '
        'link has Reconnect. A token or key error has Open Settings. The '
        'dialog shows Retry in progress..., Next retry at: the next retry '
        'time, and Last retry: the result of the last retry. Copy status '
        'copies the status and the end of the log with private values masked.',
  ),
  'configfolder': HelpTopic(
    title: 'Config folder',
    // FB Changed (20261220): Windows and Linux installs keep their files
    // inside the app folder now, in a userdata folder next to the app file.
    // The old body is kept, commented, for history.
    // body: 'The app keeps its settings, layouts, themes and source files in '
    //     'this folder.\n\n'
    //     'Radar, satellite and storm sources are data-only JSON files in the '
    //     'config folder. Edit one and save it. The app reads it again within '
    //     'five seconds.',
    body: 'The app keeps its settings, layouts, themes, keys, logs and source '
        'files in this folder.\n\n'
        'On Windows, Linux and Raspberry Pi this is the userdata folder next '
        'to the app file, inside the folder the app is run from. Each copy of '
        'the app in its own folder has its own userdata folder, so two copies '
        'never share settings or keys. On Android the files stay in the app\'s '
        'own storage.\n\n'
        'The app folder must be writable. If the app is in a read-only folder, '
        'such as Program Files, move the whole app folder to a folder where you '
        'can save files.\n\n'
        'Radar, satellite and storm sources are data-only JSON files in the '
        'config folder. Edit one and save it. The app reads it again within '
        // FB Changed (20261220): the old last line is kept, commented, for
        // history. The one-time migration note follows it.
        // 'five seconds.',
        'five seconds.\n\n'
        'On Windows and Linux, older versions saved their files in a shared '
        'folder under AppData or ~/.local/share. On the first start of this '
        'version, the app copies those saved files into userdata once, so '
        'settings, layouts and keys are kept. The old folder stays on disk, '
        'and another copy of the app does not copy it again.',
  ),
  // FB Changed (20261215): layout editor topics.
  'editor': HelpTopic(
    title: 'Layout editor',
    body: 'The editor changes the selected layout on a copy. When you save, '
        'the copy becomes your custom layout under the Layout name you type, '
        'and it is selected in the Theme and layout list.\n\n'
        'Layout name: the name in the Theme and layout list.\n'
        'Page: pick the page to edit. The + and bin buttons add and remove a '
        'page.\n'
        'Page name: shown on the page button at the top of the dashboard.\n\n'
        // FB Changed (20261220): the tile data picker is a dialog with a scroll
        // bar that stays visible. The old lines are kept, commented, for
        // history.
        // 'Each tile row has arrows to move the tile, "Tile shows" to pick the '
        // 'type, Title for the tile heading, W and H for width and height in '
        // 'grid squares, and a bin to remove it. The row below holds the text '
        // 'size, the value size and the options for the tile type. The i '
        // 'button next to Text opens help for these shared controls. The i '
        // 'button at the end of the row opens help for the tile type.\n\n'
        // 'Add tile: adds a tile at the end of the page.\n\n'
        'Each tile row has arrows to move the tile, "Tile shows" to pick the '
        'type, Title for the tile heading, W and H for width and height in '
        'grid squares, and a bin to remove it. The row below holds the text '
        'size, the value size and the options for the tile type. The i '
        'button next to Text opens help for these shared controls. The i '
        'button at the end of the row opens help for the tile type.\n\n'
        // FB Changed (20261221): the tile picker is grouped and sorted now.
        // The old line is kept, commented, for history.
        // 'Tile shows and Add tile open the tile data picker. It has a wide '
        'Tile shows and Add tile open the tile data picker. The list is '
        'grouped under Tempest station data, 3rd party weather, Outer space '
        'and Dashboard tools, and sorted by name inside each group. It has a '
        'wide scroll bar that stays visible, so a finger can scroll the list '
        'on a touch screen. The tile list in the editor also keeps its '
        'scroll bar visible.\n\n'
        'Add tile: adds a tile at the end of the page.\n\n'
        'Save layout: in the top right corner. It stays there while you '
        'scroll the tile list. The X asks before it closes if a change is '
        'not saved. A page with no tiles cannot be saved; add a tile or '
        'remove the page.\n\n'
        // FB Changed (20261226): describe the no-data preview and its toggle.
        // The old final lines are kept, commented, for history.
        // 'Tiles fill the page in their list order, left to right and top to '
        // 'bottom, with no holes. Use a Spacer tile to end a row or leave a '
        // 'gap.',
        'Tiles fill the page in their list order, left to right and top to '
        'bottom, with no holes. Use a Spacer tile to end a row or leave a '
        'gap.\n\n'
        // FB Changed (20261227): the tile rows in the list now use the same
        // border color as the preview tiles. The old final lines are kept,
        // commented, for history.
        // 'Preview: shows the page with no data, inside a frame the size of the '
        // 'current app window. Each tile has a colored border, and the preview '
        // 'follows width, height, order and page changes as you edit. On a '
        // 'narrow or short window, Show preview and Hide preview switch it on '
        // 'and off.',
        // FB Changed (20261227): the editor tile rows now also match the
        // preview tile fill tint and corner radius. The old final lines are
        // kept, commented, for history.
        // 'Preview: shows the page with no data, inside a frame the size of the '
        // 'current app window. Each tile has a colored border, and the tile row '
        // 'in the list below has the same border color. The preview follows '
        // 'width, height, order and page changes as you edit. On a narrow or '
        // 'short window, Show preview and Hide preview switch it on and off.',
        'Preview: shows the page with no data, inside a frame the size of the '
        'current app window. Each tile has a colored border, tinted fill and '
        'rounded corners, and the tile row in the list below matches them. The '
        'preview follows width, height, order and page changes as you edit. On '
        'a narrow or short window, Show preview and Hide preview switch it on '
        'and off.',
  ),
  'tileoptions': HelpTopic(
    title: 'Tile controls',
    body: 'Arrows: move the tile up or down the list. Tiles fill the page '
        'in this order.\n\n'
        // FB Changed (20261226): the tile row now has the station picker and
        // the location controls. The old line is kept, commented, for
        // history.
        // 'Tile shows: the tile type. A new type resets the size, the title '
        // 'and the options to the defaults for that type.\n\n'
        'Tile shows: the tile type. A new type resets the size, the title '
        'and the options to the defaults for that type.\n\n'
        'Tempest station tiles (temperature, wind, rain, lightning, pressure '
        'and forecast) have a Station picker. It lists the stations from '
        'every saved weather station account, and Refresh reads the lists '
        'again. A new Tempest tile takes the only station automatically; with '
        'more than one station, choose one.\n\n'
        'Location tiles (alerts, radar, local radar, satellite, sun, moon, '
        'ISS, Santa, tropical storms, air quality and the Open-Meteo '
        'forecast) have Latitude and '
        'Longitude fields, a saved locations list and a station point '
        'shortcut. The ISS tile also has its own Days ahead and list view '
        'options in the ISS dialog.\n\n'
        'Title: the heading at the top of the tile.\n\n'
        // FB Changed (20261223): tile sizes can use half steps now and the
        // smallest tile stays one cell. The old lines are kept, commented,
        // for history.
        // 'W and H: width in grid columns and height in grid rows. The grid '
        // 'has 12 columns.\n\n'
        // 'W and H: width in grid columns and height in grid rows, in steps '
        // 'of 0.5. W runs from 0.5 to 12 and H runs from 0.5 to 8. The grid '
        // 'has 12 columns.\n\n'
        'W and H: width in grid columns and height in grid rows, in steps '
        'of 0.5. In the editor, W runs from 1 to 12 and H runs from 1 to 8. '
        'The grid has 12 columns.\n\n'
        // FB Changed (20261225): the Text size now also changes the ISS next
        // pass details and its big values. The old lines are kept, commented,
        // for history.
        // 'Text: the size of the labels in the tile, from 1 to 12. Step 4 is '
        // 'normal. Each step adds a quarter; 12 is three times normal. It also '
        // 'changes numbers drawn in the pressure gauge, line graph, rain gauge '
        // 'and wind compass.\n\n'
        // FB Changed (20261225): the ISS sentence now says that in a one
        // column tile the labels and the date still scale to the tile width.
        // The old lines are kept, commented, for history.
        // 'Text: the size of the text in the tile, from 1 to 12. Step 4 is '
        // 'normal. Each step adds a quarter; 12 is three times normal. It also '
        // 'changes numbers drawn in the pressure gauge, line graph, rain gauge '
        // 'and wind compass. On the ISS tile it changes the labels, the '
        // 'countdown, the max height value and the pass list.\n\n'
        'Text: the size of the text in the tile, from 1 to 12. Step 4 is '
        'normal. Each step adds a quarter; 12 is three times normal. It also '
        'changes numbers drawn in the pressure gauge, line graph, rain gauge '
        'and wind compass. On the ISS tile it changes the labels, the '
        'countdown, the max height value and the pass list. In a one column '
        'tile the labels and the date still scale down to the tile width.\n\n'
        'Value: the size of the big reading, from 1 to 12, on the '
        'temperature, wind, rain and pressure tiles. The big reading fits '
        'only its own space, so it does not shrink the labels.\n\n'
        'The rest of the row holds the options for the tile type: switches, '
        'number steps, display style and the tile\'s own unit.',
  ),
  // FB Changed (20261215): one help topic for every tile type in the picker.
  'tile_temperature': HelpTopic(
    title: 'Temperature tile',
    // FB Changed (20261215): the help names the measured 10 minute and one
    // hour trends and the one minute station rows they use. The old body is
    // kept, commented, for history.
    // body: 'The outside temperature from your station, with the feels like '
    //     'and dew point lines, today\'s high and low, and the change over the '
    //     'last 24 hours.\n\n'
    //     'Options: switches for High and low, 24hr diff, Feels like and Dew '
    //     'point, and the tile\'s own temperature unit.',
    // FB Changed (20261215): the help says the 24 hour difference also uses
    // the one minute station rows, with five minute rows as the fallback. The
    // old body is kept, commented, for history.
    /*
    body: 'The outside temperature from your station, with the feels like '
        'and dew point lines, today\'s high and low, and the change over the '
        'last 24 hours.\n\n'
        'Trends shows the measured change over the last 10 minutes and the '
        'last hour, from the station\'s readings, usually one minute rows. '
        'A 1h value of +3.0°F means the air is 3.0°F warmer than it was one '
        'hour ago. It is not an average rate over a longer time.\n\n'
        'Options: switches for High and low, 24hr diff, Feels like and Dew '
        'point, and the tile\'s own temperature unit.',
    */
    // FB Changed (20261216): the help now gives both trend formulas, the
    // reason the numbers differ and the PiConsole 3h rate switch. The old body
    // is kept, commented, for history.
    /*
    body: 'The outside temperature from your station, with the feels like '
        'and dew point lines, today\'s high and low, and the change over the '
        'last 24 hours.\n\n'
        'Trends shows the measured change over the last 10 minutes and the '
        'last hour, from the station\'s one minute rows. The 24hr diff uses '
        'the one minute row for the same time yesterday. When one minute rows '
        'are not available, five minute rows are the fallback, and the tile '
        'returns to one minute rows as soon as they are available again. If '
        'the station history cannot be read, the tile uses the measured '
        'session history or the nearest forecast hour as the last fallback.\n\n'
        'A 1h value of +3.0°F means the air is 3.0°F warmer than it was one '
        'hour ago. It is not an average rate over a longer time.\n\n'
        'Options: switches for High and low, 24hr diff, Feels like and Dew '
        'point, and the tile\'s own temperature unit.',
    */
    body: 'The outside temperature from your station, with the feels like '
        'and dew point lines, today\'s high and low, and the change over the '
        'last 24 hours.\n\n'
        'Trends shows the measured change over the last 10 minutes and the '
        'last hour, from the station\'s one minute rows. The 24hr diff uses '
        'the one minute row for the same time yesterday. When one minute rows '
        'are not available, five minute rows are the fallback, and the tile '
        'returns to one minute rows as soon as they are available again. If '
        'the station history cannot be read, the tile uses the measured '
        'session history or the nearest forecast hour as the last fallback.\n\n'
        'The 1h line is the app method: now minus the reading 1 hour ago. '
        'A 1h value of +3.0°F means the air is 3.0°F warmer than it was one '
        'hour ago. It is a 1 hour change, not an average rate over a longer '
        'time.\n\n'
        // FB Changed (20261216): the option label no longer says PiConsole.
        // The old line is kept, commented, for history.
        // 'The PiConsole 3h rate switch adds a 3h line and is off by default. '
        'The 3h rate switch adds a 3h line and is off by default. '
        'The 3h line is the PiConsole method: (now minus the reading 3 hours '
        'ago) divided by the actual hours between the two readings. A 3h '
        'value of +3.8°F/hr means the air rose 3.8°F per hour on average over '
        'those 3 hours. PiConsole and this app use the same station data. The '
        'numbers differ because the 1h line is a 1 hour change and the 3h '
        'line is a 3 hour average rate. The 1h line reacts faster to a new '
        'change; the 3h line smooths a short spike over 3 hours.\n\n'
        // FB Changed (20261216): the option label no longer says PiConsole.
        // The old line is kept, commented, for history.
        // 'Options: switches for High and low, 24hr diff, PiConsole 3h rate, '
        'Options: switches for High and low, 24hr diff, 3h rate, '
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final line is kept, commented, for history.
        // 'Feels like and Dew point, and the tile\'s own temperature unit.',
        'Feels like and Dew point, and the tile\'s own temperature unit.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  'tile_wind': HelpTopic(
    title: 'Wind tile',
    // FB Changed (20261215): the help names the wind sock height and place.
    // The old body is kept, commented, for history.
    // body: 'Wind speed and direction from your station, the compass rose and '
    //     'the highest gust today.\n\n'
    //     'Options: switch for the compass rose, and the tile\'s own wind '
    //     'unit. The compass letters follow the Text size.',
    // FB Changed (20261215): the wind sock now sits on the left side in a
    // wide tile. The old body is kept, commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind sock sits beside '
        'the compass rose at the same height. In a narrow tile it sits beside '
        'the wind speed.\n\n'
        'Options: switch for the compass rose, and the tile\'s own wind '
        'unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261215): the data is on the left and the wind sock is on
    // the right of the data, with the cloth at the top of the pole. The old
    // body is kept, commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind sock sits on the '
        'left side at the height of the compass rose. In a narrow tile it '
        'sits beside the wind speed.\n\n'
        'Options: switch for the compass rose, and the tile\'s own wind '
        'unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261215): the help names the wind sock switch and says the
    // sock keeps its place when the compass rose is off. The old body is kept,
    // commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. In a '
        'narrow tile the sock sits beside the wind speed.\n\n'
        'Options: switch for the compass rose, and the tile\'s own wind '
        'unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261215): the help explains the knot lift, the stripes and
    // the bridle strings. The old body is kept, commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261215): the help now names the slight 3D view, so the
    // lift is clear for every wind direction. The old body is kept,
    // commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'The wind sock follows the wind in knots. It hangs limp below 3 '
        'knots and lifts as the wind rises. At 3 to 6 knots it sits 15 to 30 '
        'degrees off the pole, at 7 to 8 knots about 45 degrees, at 10 to 12 '
        'knots 60 to 75 degrees, and at 15 knots or more it is level. It '
        'shows one white stripe for each 3 knots, up to five stripes at 15 '
        'knots or more. Two strings hold the sock away from the pole, and the '
        'sock turns around the pole to point downwind.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261215): the help now explains the five fixed bands, the
    // filled bands lifting while empty bands hang limp, and the raised view
    // that shows north and south winds in depth. The old body is kept,
    // commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'The wind sock follows the wind in knots. It hangs limp below 3 '
        'knots and lifts as the wind rises. At 3 to 6 knots it sits 15 to 30 '
        'degrees off the pole, at 7 to 8 knots about 45 degrees, at 10 to 12 '
        'knots 60 to 75 degrees, and at 15 knots or more it is level. It '
        'shows one white stripe for each 3 knots, up to five stripes at 15 '
        'knots or more. Two strings hold the sock away from the pole, and the '
        'sock turns around the pole to point downwind. The sock is drawn in a '
        'slight 3D view, so the lift shows for every wind direction.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261216): the help now says the stripes go all the way
    // around the cloth and that the raised view leans the filled bands at low
    // speed, so the near and far depth is clear. The old body is kept,
    // commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'The wind sock always has five bands, orange, white, orange, white, '
        'orange, from the mouth to the tail. The wind fills the bands from the '
        'mouth: one band at 3 knots, then one more for each 3 knots, and all '
        'five at 15 knots or more. A filled band lifts with the wind; an empty '
        'band hangs limp from the band before it, so at 3 knots only the first '
        'band is up and the other four hang down.\n\n'
        'The lift follows the wind in knots. It hangs limp below 3 knots, sits '
        '15 to 30 degrees off the pole at 3 to 6 knots, about 45 degrees at 7 '
        'to 8 knots, 60 to 75 degrees at 10 to 12 knots, and is level at 15 '
        'knots or more. Two strings hold the mouth away from the pole, and the '
        'sock turns downwind.\n\n'
        'The sock is drawn from a raised view that looks down at the pole. A '
        'north wind comes toward you in front of the pole, and a south wind '
        'goes away behind the pole. East and west winds point left and right.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261216): the help now separates the cloth lift from the
    // extra lean in the raised view and names the mouth hoop. The old body is
    // kept, commented, for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'The wind sock always has five bands, orange, white, orange, white, '
        'orange, from the mouth to the tail. The bands are rings around the '
        'cloth, so the stripes show from every side. The wind fills the bands '
        'from the mouth: one band at 3 knots, then one more for each 3 knots, '
        'and all five at 15 knots or more. A filled band lifts with the wind; '
        'an empty band hangs limp from the band before it, so at 3 knots only '
        'the first band is up and the other four hang down.\n\n'
        'The lift follows the wind in knots. It hangs limp below 3 knots, sits '
        '15 to 30 degrees off the pole at 3 to 6 knots, about 45 degrees at 7 '
        'to 8 knots, 60 to 75 degrees at 10 to 12 knots, and is level at 15 '
        'knots or more. Two strings hold the mouth away from the pole, and the '
        'sock turns downwind.\n\n'
        'The sock is drawn from a raised view that looks down at the pole. A '
        'north wind comes toward you in front of the pole, and a south wind '
        'goes away behind the pole. East and west winds point left and right. '
        'At 3 to 6 knots the raised view leans the filled bands a little more '
        'and draws a toward sock larger and an away sock smaller, so the near '
        'and far depth is clear. The empty bands still hang limp.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    // FB Changed (20261216): the tile now shows one wind compass: the compass
    // rose with the sock as its pointer. The filled bands lie level downwind
    // and the unfilled bands droop as a tail. The old body is kept, commented,
    // for history.
    /*
    body: 'Wind speed and direction from your station, the compass rose and '
        'the highest gust today. In a wide tile the wind data sits on the '
        'left and the wind sock sits on the right of the data, at the height '
        'of the compass rose, with the cloth at the top of the pole. The sock '
        'keeps the same place when the compass rose is off. In a narrow tile '
        'the sock sits beside the wind speed.\n\n'
        'The wind sock always has five bands, orange, white, orange, white, '
        'orange, from the mouth to the tail. The bands are rings around the '
        'cloth, so the stripes show from every side. The wind fills the bands '
        'from the mouth: one band at 3 knots, then one more for each 3 knots, '
        'and all five at 15 knots or more. A filled band lifts with the wind; '
        'an empty band hangs limp from the band before it, so at 3 knots only '
        'the first band is up and the other four hang down.\n\n'
        'The cloth lift follows the wind in knots. The cloth hangs limp below '
        '3 knots, lifts 15 to 30 degrees off the pole at 3 to 6 knots, about '
        '45 degrees at 7 to 8 knots, 60 to 75 degrees at 10 to 12 knots, and '
        'is level at 15 knots or more. Two strings hold the mouth away from '
        'the pole, and the sock turns downwind.\n\n'
        'The sock is drawn from a raised view that looks down at the pole. A '
        'north wind comes toward you in front of the pole, and a south wind '
        'goes away behind the pole. East and west winds point left and right. '
        'At 3 to 6 knots the raised view leans the filled bands a little more '
        'than the cloth lift and draws a toward sock larger and an away sock '
        'smaller, so the near and far depth is clear. The mouth hoop opens '
        'toward you for a toward wind and shows its closed back for an away '
        'wind. The empty bands still hang limp.\n\n'
        'Options: switches for the compass rose and the wind sock, and the '
        'tile\'s own wind unit. The compass letters follow the Text size.',
    */
    body: 'Wind speed and direction from your station, the highest gust '
        'today, and a wind compass on the right of the data. The compass is '
        'the compass rose with one wind sock as its pointer.\n\n'
        'The sock always has five bands, orange, white, orange, white, '
        'orange, from the hub to the tail. The wind fills the bands from the '
        'hub: one band at 3 knots, then one more for each 3 knots, and all '
        'five at 15 knots or more. The filled bands lie level downwind as the '
        'pointer, so the pointer points to where the wind goes and its length '
        'shows the wind value. The unfilled bands droop down from the tip as a '
        // FB Changed (20261216): a calm sock now droops down the screen from
        // the hub, so it stays visible in the top-down view. The old lines are
        // kept, commented, for history.
        // 'limp tail. So a sock that is not fully extended shows its tail, and a '
        // 'calm wind below 3 knots hangs all five bands down at the hub.\n\n'
        'limp tail. So a sock that is not fully extended shows its tail, and a '
        'calm wind below 3 knots droops all five bands down from the hub.\n\n'
        // FB Changed (20261224): the compass now grows with the tile and
        // stacks above the readings in a tall tile, so the help says so. The
        // old lines are kept, commented, for history.
        // 'The compass fills the height of the tile and reaches the right edge, '
        // 'so a larger tile shows a larger compass.\n\n'
        'The compass grows with the tile. In a tall tile it sits above the '
        'wind readings.\n\n'
        'The rose has ticks, the compass letters and an orange marker on the '
        'rim at the point the wind comes from. The compass letter for that '
        'point also turns orange.\n\n'
        // FB Changed (20261216): the switch is named Wind compass now. The old
        // option lines are kept, commented, for history.
        // 'Options: switch for the compass rose, which shows or hides the whole '
        // 'wind compass, and the tile\'s own wind unit. The compass letters '
        // 'follow the Text size.',
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final lines are kept, commented, for history.
        // 'Options: switch for the wind compass, which shows or hides the whole '
        // 'graphic, and the tile\'s own wind unit. The compass letters follow '
        // 'the Text size.',
        'Options: switch for the wind compass, which shows or hides the whole '
        'graphic, and the tile\'s own wind unit. The compass letters follow '
        'the Text size.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  'tile_rain': HelpTopic(
    title: 'Rain tile',
    // FB Changed (20261215): the help names the centre section. The old body
    // is kept, commented, for history.
    /*
    body: 'The rain gauge and sky icon for your station, with the rain '
        'total for today.\n\n'
        'Options: switch for Today total, and the tile\'s own rain unit. '
        'Settings, Rain picks measured station rain or nearcast rain.',
    */
    // FB Changed (20261223): the measured total now comes from the REST
    // forecast, not the WebSocket daily rain field. The old body is kept,
    // commented, for history.
    // body: 'The rain gauge and sky icon for your station, with the rain '
    //     'total for today. The current state sits at the top of the centre '
    //     'section and the sky icon fills the space below it.\n\n'
    //     'Options: switch for Today total, and the tile\'s own rain unit. '
    //     'Settings, Rain picks measured station rain or nearcast rain.',
    body: 'The rain gauge and sky icon for your station, with the rain '
        'total for today. The current state sits at the top of the centre '
        'section and the sky icon fills the space below it.\n\n'
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final lines are kept, commented, for history.
        // 'Options: switch for Today total, and the tile\'s own rain unit. '
        // 'Settings, Rain picks REST forecast measured rain or nearcast rain.',
        'Options: switch for Today total, and the tile\'s own rain unit. '
        'Settings, Rain picks REST forecast measured rain or nearcast rain.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  'tile_lightning': HelpTopic(
    title: 'Lightning tile',
    // FB Changed (20261215): the help names the bolt icon. The old body is
    // kept, commented, for history.
    /*
    body: 'Lightning strikes near your station for today, with the distance '
        'and time of the last strike and a count by distance.',
    */
    body: 'Lightning strikes near your station for today, with the distance '
        'and time of the last strike and a count by distance. A bolt icon '
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final line is kept, commented, for history.
        // 'flashes when a new strike is detected.',
        'flashes when a new strike is detected.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  'tile_pressure': HelpTopic(
    title: 'Pressure tile',
    // FB Changed (20261215): the help says the value is sea level pressure,
    // like the Tempest app and PiConsole, and names the one minute rows the
    // trends use. The old body is kept, commented, for history.
    /*
    body: 'The barometric pressure at your station, in the chosen unit. It '
        'shows the 1 hour and 3 hour trends, and today\'s high and low with '
        'the time of each.\n\n'
        'The picture is a line graph of the recent pressure or a round '
        'gauge. The graph has its own low, middle and high numbers and the '
        'time at each end. A three character gap separates the value text '
        'from the graph or gauge.\n\n'
        'Options: Display picks Line graph or Gauge, and the tile\'s own '
        'pressure unit. The Value size changes the big number. The Text '
        'size changes the labels and the numbers drawn in the graph or '
        'gauge.',
    */
    // FB Changed (20261215): the help says inches of mercury use two decimal
    // places on every pressure number. The old body is kept, commented, for
    // history.
    /*
    body: 'The barometric pressure at your station, reduced to sea level, in '
        'the chosen unit. This is the same sea level value the Tempest app '
        'and PiConsole show, not the raw station pressure. The 1 hour and 3 '
        'hour trends and today\'s high and low use the station\'s one minute '
        'rows. When one minute rows are not available, five minute rows are '
        'the fallback, and the tile returns to one minute rows as soon as '
        'they are available again.\n\n'
        'The picture is a line graph of the recent pressure or a round '
        'gauge. The graph has its own low, middle and high numbers and the '
        'time at each end. A three character gap separates the value text '
        'from the graph or gauge.\n\n'
        'Options: Display picks Line graph or Gauge, and the tile\'s own '
        'pressure unit. The value size changes the big number. The text '
        'size changes the labels and the numbers drawn in the graph or '
        'gauge.',
    */
    // FB Changed (20261216): the help says inches of mercury use three decimal
    // places on every pressure number, like the Tempest app. The old body is
    // kept, commented, for history.
    /*
    body: 'The barometric pressure at your station, reduced to sea level, in '
        'the chosen unit. This is the same sea level value the Tempest app '
        'and PiConsole show, not the raw station pressure. The 1 hour and 3 '
        'hour trends and today\'s high and low use the station\'s one minute '
        'rows. When one minute rows are not available, five minute rows are '
        'the fallback, and the tile returns to one minute rows as soon as '
        'they are available again.\n\n'
        'When the pressure unit is inches of mercury, the value, the graph or '
        'gauge scale, the trend rows and the high and low all show two decimal '
        'places.\n\n'
        'The picture is a line graph of the recent pressure or a round '
        'gauge. The graph has its own low, middle and high numbers and the '
        'time at each end. A three character gap separates the value text '
        'from the graph or gauge.\n\n'
        'Options: Display picks Line graph or Gauge, and the tile\'s own '
        'pressure unit. The value size changes the big number. The text '
        'size changes the labels and the numbers drawn in the graph or '
        'gauge.',
    */
    body: 'The barometric pressure at your station, reduced to sea level, in '
        'the chosen unit. This is the same sea level value the Tempest app '
        'and PiConsole show, not the raw station pressure. The 1 hour and 3 '
        'hour trends and today\'s high and low use the station\'s one minute '
        'rows. When one minute rows are not available, five minute rows are '
        'the fallback, and the tile returns to one minute rows as soon as '
        'they are available again.\n\n'
        'When the pressure unit is inches of mercury, the value, the graph or '
        'gauge scale, the trend rows and the high and low all show three '
        'decimal places.\n\n'
        'The picture is a line graph of the recent pressure or a round '
        'gauge. The graph has its own low, middle and high numbers and the '
        'time at each end. A three character gap separates the value text '
        'from the graph or gauge.\n\n'
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final lines are kept, commented, for history.
        // 'Options: Display picks Line graph or Gauge, and the tile\'s own '
        // 'pressure unit. The value size changes the big number. The text '
        // 'size changes the labels and the numbers drawn in the graph or '
        // 'gauge.',
        'Options: Display picks Line graph or Gauge, and the tile\'s own '
        'pressure unit. The value size changes the big number. The text '
        'size changes the labels and the numbers drawn in the graph or '
        'gauge.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  // FB Changed (20261220): the combined Sun and moon tile is retired. The old
  // help topic is kept, commented, for history.
  /*
  'tile_astronomy': HelpTopic(
    title: 'Sun and moon (combined) tile',
    body: 'One tile that shows sun and moon times together. The separate Sun '
        'tile and Moon tile show the same data in more detail.',
  ),
  */
  'tile_sun': HelpTopic(
    title: 'Sun tile',
    // FB Changed (20261215): the help names the new Earth daylight picture.
    // The old body is kept, commented, for history.
    // body: 'Sunrise, sunset, day length, the UV index and solar radiation for '
    //     'your station.',
    // FB Changed (20261222): the Sun tile works from the Settings location
    // too, not only from a station. The old line is kept, commented, for
    // history.
    // body: 'Sunrise, sunset, day length, the UV index and solar radiation for '
    //     'your station.\n\n'
    body: 'Sunrise, sunset, day length, the UV index and solar radiation for '
        'your location. The location is the latitude and longitude in '
        'Settings; when those are empty, the app uses the station location.'
        '\n\n'
        // FB Changed (20261224): the night shade is lighter now so the land
        // and water still show. The old lines are kept, commented, for history.
        // 'It also shows an Earth picture with the daylight side bright and the '
        // 'night side dark for the current time. The day and night edge is '
        // FB Changed (20261224): the lighter shade was too light to tell day
        // from night. The night side is darker again. The old active lines are
        // kept, commented, for history.
        // 'It also shows an Earth picture with the daylight side bright and the '
        // 'night side shaded so the land and water still show. The day and '
        // 'night edge is '
        // FB Changed (20261225): the Sun tile now shows a globe centered on
        // the location, so the help text names the globe. The old lines are
        // kept, commented, for history.
        // 'It also shows an Earth picture with the daylight side bright and the '
        // 'night side dark. The land and water still show a little at night. '
        // 'The day and night edge is '
        // 'calculated on this device with the NOAA solar equations from a NASA '
        // 'Blue Marble map.',
        'It also shows a globe centered on your location with the daylight '
        'side bright and the night side dark. The land and water still show '
        'a little at night. The day and night edge is calculated on this '
        'device with the NOAA solar equations. The land shape comes from '
        // FB Changed (20261225): the globe now has country borders. The old
        // final line is kept, commented, for history.
        // 'Natural Earth.',
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'Natural Earth. A light country border outlines the countries for '
        // 'reference.',
        'Natural Earth. A light country border outlines the countries for '
        'reference.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_moon': HelpTopic(
    title: 'Moon tile',
    // FB Changed (20261215): the help says the moon picture fills the tile.
    // The old body is kept, commented, for history.
    // body: 'The moon phase, moonrise and moonset, and the next moon phases. '
    //     'The moon data is calculated on this device.',
    // FB Changed (20261215): the help names the centred moon and the left and
    // right sides. The old body is kept, commented, for history.
    /*
    body: 'The moon phase, moonrise and moonset, and the next moon phases. '
        'The moon picture grows to fill the tile in a wide tile. The moon '
        'data is calculated on this device.',
    */
    // FB Changed (20261225): the help now says the Moon turns half a circle
    // for the southern hemisphere. The old body is kept, commented, for
    // history.
    /*
    body: 'The moon phase, moonrise and moonset, and the next moon phases. '
        'In a wide tile the moon sits in the centre, with the next new moon '
        'and moonrise on the left side and the next full moon and moonset '
        // FB Changed (20261225): the help names the lunar surface and the lit
        // shape. The old final line is kept, commented, for history.
        // 'on the right side. The moon data is calculated on this device.',
        // FB Changed (20261225): the help now names the real NASA Moon
        // picture. The old lines are kept, commented, for history.
        // 'on the right side. The Moon picture shows its dark plains, craters '
        // 'and the correct lit shape for the phase. The moon data is '
        // 'calculated on this device.',
        'on the right side. The Moon picture uses the NASA Lunar '
        'Reconnaissance Orbiter color map, with the dark plains, craters '
        'and the correct lit shape for the phase. The moon data is '
        'calculated on this device.',
    */
    body: 'The moon phase, moonrise and moonset, and the next moon phases. '
        'In a wide tile the moon sits in the centre, with the next new moon '
        'and moonrise on the left side and the next full moon and moonset '
        'on the right side. The Moon picture uses the NASA Lunar '
        'Reconnaissance Orbiter color map, with the dark plains, craters '
        'and the correct lit shape for the phase. In the southern hemisphere '
        'the Moon is turned half a circle, so the lit side and the dark side '
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'match the view from there. The moon data is calculated on this '
        // 'device.',
        'match the view from there. The moon data is calculated on this '
        'device.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_forecast': HelpTopic(
    title: 'Forecast tile',
    // FB Changed (20261215): the help names the sky icon and the whole degree
    // high and low. The old body is kept, commented, for history.
    /*
    body: 'The WeatherFlow forecast for the next days, day by day.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.',
    */
    // FB Changed (20261231): the Tempest forecast tile now shares the six
    // column look of the Open-Meteo tile, with wind, conditions and the
    // precipitation amount. The old body is kept, commented, for history.
    /*
    body: 'The WeatherFlow forecast for the next days, day by day, with a '
        'sky icon and whole degree high and low.\n\n'
        // FB Changed (20261226): the tile now names the layout editor station
        // picker. The old final line is kept, commented, for history.
        // 'Option: Days sets how many days to show, from 1 to 7.',
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
    */
    // FB Changed (20261231): both forecast tiles now show the daily average
    // wind speed and the speed weighted mean direction, so the help says so.
    // The old body is kept, commented, for history.
    /*
    body: 'The WeatherFlow forecast for the next days, day by day. Each day is '
        'one line in six columns under icon headings: the day, the sky icon, '
        'the conditions text, the precipitation chance with its amount and '
        'type, the high and low temperature, and the wind speed with its '
        'direction. Values that belong together stack inside their column, '
        'such as the high over the low. A dry day shows only the chance and '
        'the amount, with no precipitation type.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
    */
    body: 'The WeatherFlow forecast for the next days, day by day. Each day is '
        'one line in six columns under icon headings: the day, the sky icon, '
        'the conditions text, the precipitation chance with its amount and '
        'type, the high and low temperature, and the daily average wind speed '
        'with its mean direction. Values that belong together stack inside '
        'their column, such as the high over the low. A dry day shows only '
        'the chance and the amount, with no precipitation type.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'In the layout editor, Station picks the weather station account and '
        'station for this tile. With one saved station, the tile binds to it.',
  ),
  // FB Changed (20261228): help for the separate Open-Meteo forecast tile.
  // This topic is new.
  'tile_openMeteo': HelpTopic(
    title: 'Open-Meteo forecast tile',
    // FB Changed (20261231): each day now shows a sky icon and the conditions
    // text, with the same row style as the Tempest forecast tile. The old
    // body is kept, commented, for history.
    /*
    body: 'The daily forecast from Open-Meteo for the next days, separate '
        'from the Tempest station forecast tile. Each day shows the low and '
        'high temperature, the maximum wind with its direction, and the '
        'precipitation chance with its type, such as Rain, Snow, Showers or '
        'Thunderstorm.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'The tile shows "Forecast powered by Open-Meteo". Press that line to '
        'open the official Open-Meteo page. Open-Meteo data is offered under '
        'CC BY 4.0. No API key is needed.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
    */
    // FB Changed (20261231): the tile now shows one line per day in columns
    // under icon headings, and a dry day leaves off the None precipitation
    // type. The old body is kept, commented, for history.
    /*
    body: 'The daily forecast from Open-Meteo for the next days, separate '
        'from the Tempest station forecast tile. Each day shows a sky icon, '
        'the low and high temperature, the maximum wind with its direction, '
        'the precipitation chance with its type, such as Rain, Snow, Showers '
        'or Thunderstorm, and the conditions text.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'The tile shows "Forecast powered by Open-Meteo". Press that line to '
        'open the official Open-Meteo page. Open-Meteo data is offered under '
        'CC BY 4.0. No API key is needed.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
    */
    // FB Changed (20261231): the Open-Meteo tile now shows the precipitation
    // amount too, so both forecast tiles have the same information and look.
    // The old body is kept, commented, for history.
    /*
    body: 'The daily forecast from Open-Meteo for the next days, separate '
        'from the Tempest station forecast tile. Each day is one line in six '
        'columns under icon headings: the day, the sky icon, the conditions '
        'text, the precipitation chance with its type, the high and low '
        'temperature, and the wind speed with its direction. Values that '
        'belong together stack inside their column, such as the high over the '
        'low. A day with no precipitation shows only the chance, with no '
        'type.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'The tile shows "Forecast powered by Open-Meteo". Press that line to '
        'open the official Open-Meteo page. Open-Meteo data is offered under '
        'CC BY 4.0. No API key is needed.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
    */
    // FB Changed (20261231): the Open-Meteo tile now shows the daily average
    // wind speed and the speed weighted mean direction, like the Tempest
    // tile, so the help says so. The old body is kept, commented, for history.
    /*
    body: 'The daily forecast from Open-Meteo for the next days, separate '
        'from the Tempest station forecast tile. Each day is one line in six '
        'columns under icon headings: the day, the sky icon, the conditions '
        'text, the precipitation chance with its amount and type, the high and '
        'low temperature, and the wind speed with its direction. Values that '
        'belong together stack inside their column, such as the high over the '
        'low. A dry day shows only the chance and the amount, with no '
        'precipitation type.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'The tile shows "Forecast powered by Open-Meteo". Press that line to '
        'open the official Open-Meteo page. Open-Meteo data is offered under '
        'CC BY 4.0. No API key is needed.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
    */
    body: 'The daily forecast from Open-Meteo for the next days, separate '
        'from the Tempest station forecast tile. Each day is one line in six '
        'columns under icon headings: the day, the sky icon, the conditions '
        'text, the precipitation chance with its amount and type, the high and '
        'low temperature, and the daily average wind speed with its mean '
        'direction. Values that belong together stack inside their column, '
        'such as the high over the low. A dry day shows only the chance and '
        'the amount, with no precipitation type.\n\n'
        'Option: Days sets how many days to show, from 1 to 7.\n\n'
        'The tile shows "Forecast powered by Open-Meteo". Press that line to '
        'open the official Open-Meteo page. Open-Meteo data is offered under '
        'CC BY 4.0. No API key is needed.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_alerts': HelpTopic(
    title: 'Alerts tile',
    // FB Changed (20261222): the tile now shows one line per alert, so the
    // help says so. The old opening lines are kept, commented, for history.
    // body: 'Active weather alerts for your area from the configured alert '
    //     'sources. Press an alert to open its official page in your browser.\n\n'
    // FB Changed (20261222): the tile now opens the alert details dialog with
    // the covered area, full warning text and safety steps. The old lines
    // are kept, commented, for history.
    // body: 'Active weather alerts for your area from the configured alert '
    //     'sources. Each alert shows its title, source and issue time on one '
    //     'line. Press an alert to open its official page in your browser.\n\n'
    // FB Changed (20261231): the Europe MeteoAlarm source now supplies alerts,
    // so the help names all three official alert regions. The old body is kept,
    // commented, for history.
    /*
    body: 'Active weather alerts for your area from the configured alert '
        'sources. Each alert shows its title, source and issue time on one '
        'line. Press an alert to open its details: the covered area, the full '
        'warning text and the safety steps. Press the alert in the dialog to '
        'open its official page in your browser.\n\n'
        // FB Changed (20261222): old line kept, commented, for history.
        // 'Option: Items sets how many alerts to show, from 1 to 6.',
        'Option: Items sets how many alerts to show, from 1 to 6.\n\n'
        // FB Changed (20261222): the tile help points to the footer ticker.
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'The Show alert ticker option in Settings, Look and layout, also shows '
        // 'active alerts in the dashboard footer on every page, even when this '
        // 'tile is not on the page.',
        'The Show alert ticker option in Settings, Look and layout, also shows '
        'active alerts in the dashboard footer on every page, even when this '
        'tile is not on the page.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
    */
    // FB Changed (20270101): some alert feeds send no description or
    // instruction, so the wording no longer promises full text or steps.
    // The old lines are kept, commented, for history.
    // body: 'Active weather alerts for your area from the configured alert '
    //     'sources: NWS in the United States, ECCC in Canada and MeteoAlarm in '
    //     'Europe. Each alert shows its title, source and issue time on one '
    //     'line. Press an alert to open its details: the covered area, the full '
    //     'warning text and the safety steps. Press the alert in the dialog to '
    //     'open its official page in your browser.\n\n'
    body: 'Active weather alerts for your area from the configured alert '
        'sources: NWS in the United States, ECCC in Canada and MeteoAlarm in '
        'Europe. Each alert shows its title, source and issue time on one '
        'line. Press an alert to open its details: the covered area and any '
        'warning text and safety steps the source provides. Press the alert '
        'in the dialog to open its official page in your browser.\n\n'
        // FB Changed (20261222): old line kept, commented, for history.
        // 'Option: Items sets how many alerts to show, from 1 to 6.',
        'Option: Items sets how many alerts to show, from 1 to 6.\n\n'
        // FB Changed (20261222): the tile help points to the footer ticker.
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'The Show alert ticker option in Settings, Look and layout, also shows '
        // 'active alerts in the dashboard footer on every page, even when this '
        // 'tile is not on the page.',
        'The Show alert ticker option in Settings, Look and layout, also shows '
        'active alerts in the dashboard footer on every page, even when this '
        'tile is not on the page.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_radar': HelpTopic(
    title: 'Radar tile',
    body: 'A radar loop for the national or regional view from the selected '
        'radar source. Press the tile for a large view.\n\n'
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'Options: Frames sets how many frames to show (0 means all), and Loop '
        // 'speed sets the wait between frames. "Use Settings" keeps the speed '
        // 'from Settings, Loops and image sources.',
        'Options: Frames sets how many frames to show (0 means all), and Loop '
        'speed sets the wait between frames. "Use Settings" keeps the speed '
        'from Settings, Loops and image sources.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_localRadar': HelpTopic(
    title: 'Local radar tile',
    // FB Changed (20261220): the local radar now uses the NEXRAD Level 2
    // super-resolution base reflectivity at tilt 1. The old body is kept,
    // commented, for history.
    // body: 'A radar loop from the nearest NWS radar station, with state lines '
    //     'and major roads on top. Press the tile for a large view.\n\n'
    //     'Options: Frames sets how many frames to show (0 means all), and Loop '
    //     'speed sets the wait between frames.',
    // FB Changed (20261221): the city labels were removed on request because
    // the list was too small. The old body is kept, commented, for history.
    /*
    body: 'A radar loop from the nearest NWS radar station, with county '
        'lines, state lines, major roads and the largest city names on top. '
        'The app downloads the official NOAA/NWS '
        'NEXRAD Level 2 file and draws the super-resolution base reflectivity '
        'at tilt 1 (the lowest elevation cut, 0.25 km gates) on this device. '
        'If that file cannot be read, the tile uses the RIDGE loop or the '
        'smallest regional source. Press the tile for a large view.\n\n'
        'County lines come from the U.S. Census Bureau TIGERweb service. The '
        'city labels use U.S. Census Bureau population totals and place '
        'locations. Only the largest cities in view show, and a label that '
        'would overlap another is skipped.\n\n'
        'Options: Frames sets how many frames to show (0 means all), and Loop '
        'speed sets the wait between frames.',
    */
    body: 'A radar loop from the nearest NWS radar station, with county '
        'lines, state lines and major roads on top. The app downloads the '
        'official NOAA/NWS NEXRAD Level 2 file and draws the '
        'super-resolution base reflectivity at tilt 1 (the lowest elevation '
        'cut, 0.25 km gates) on this device. If that file cannot be read, the '
        'tile uses the RIDGE loop or the smallest regional source. Press the '
        'tile for a large view.\n\n'
        'County lines come from the U.S. Census Bureau TIGERweb service.\n\n'
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'Options: Frames sets how many frames to show (0 means all), and Loop '
        // 'speed sets the wait between frames.',
        'Options: Frames sets how many frames to show (0 means all), and Loop '
        'speed sets the wait between frames.\n\n'
        // FB Changed (20261228): the old last line is kept, commented, for
        // history. The NWS alert overlay note follows it.
        // 'this tile. Clear both to use the default location in Settings.',
        'this tile. Clear both to use the default location in Settings.\n\n'
        // FB Changed (20261228): the help now names the two alert layer
        // switches and the opacity slider. The old lines are kept, commented,
        // for history.
        // 'For USA locations, the tile can draw the NWS warning and hazard map '
        // 'layers over the radar. The Show alerts on local radar switch in '
        // 'Settings, Look and layout, turns this overlay on or off.',
        'For USA locations, the tile can draw the NWS warning and hazard map '
        'layers over the radar. In Settings, Look and layout, the Show '
        // FB Changed (20261228): the help now uses the Short-fuse warnings
        // switch title. The old lines are kept, commented, for history.
        // 'alerts on local radar switch turns the overlay and the alert count '
        // 'badge on or off. The Warnings switch sets the short-fuse warning '
        // 'areas, the Watches and advisories switch sets the watch, advisory '
        // 'and long-duration hazard areas, and the Alert overlay opacity '
        // 'slider sets how solid the areas look.',
        'alerts on local radar switch turns the overlay and the alert count '
        'badge on or off. The Short-fuse warnings switch sets the tornado, '
        'severe thunderstorm, flash flood and special marine warning areas. '
        // FB Changed (20261228): the help now mentions the alert area status
        // note on the tile and the large view. The old lines are kept,
        // commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look.',
        // FB Changed (20261228): the help now names the alert area tap. The old
        // last lines are kept, commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look. The tile and the large view show a short '
        // 'note when the alert areas are old, failed to load or paused.',
        // FB Changed (20261228): the help now says that the tap opens an alert
        // for this location and that it works in the large view, so the help
        // does not promise areas that are not loaded for the location. The old
        // lines are kept, commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look. The tile and the large view show a short '
        // 'note when the alert areas are old, failed to load or paused. Press '
        // 'an alert area on the map to open that alert\'s details.',
        // FB Changed (20261228): the tap now covers every alert area drawn on
        // the radar box, not only an area at the tile point, so the help says
        // so. The old last lines are kept, commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look. The tile and the large view show a short '
        // 'note when the alert areas are old, failed to load or paused. Press '
        // 'an alert area for this location on the map to open that alert\'s '
        // 'details in the tile or the large view.',
        // FB Changed (20261230): the help now names the radar view and set
        // point counts, the alert list scope, distance and map actions, the
        // point markers and outline patterns. The old lines are kept,
        // commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look. The tile and the large view show a short '
        // 'note when the alert areas are old, failed to load or paused. Press '
        // 'any alert area drawn on the map to open that alert\'s details in '
        // 'the tile or the large view.',
        // FB Changed (20261230): alert areas are outlines only now, and the
        // legend sits beside the frame and update times, off the radar. The
        // old wording lines are kept, commented, for history.
        // 'The Watches and advisories switch sets the watch, advisory and '
        // 'long-duration hazard areas. The Alert overlay opacity slider sets '
        // 'how solid the areas look. The tile and the large view show a short '
        // 'note when the alert areas are old, failed to load or paused. Press '
        // 'any alert area drawn on the map to open that alert\'s details in '
        // 'the tile or the large view.\n\n'
        'The Watches and advisories switch sets the watch, advisory and '
        'long-duration hazard areas. The Alert overlay opacity slider sets '
        'how strong the outline colors look. Alert areas are outlines only, '
        'with no fill, so the radar data stays clear. The tile and the large '
        'view show a short note when the alert areas are old, failed to load '
        'or paused. Press any alert area drawn on the map to open that '
        'alert\'s details in the tile or the large view.\n\n'
        // FB Changed (20261230): the badge opens the alert details for one
        // alert or the alert list for more than one. The old lines are kept,
        // commented, for history.
        // 'The alert badge shows the number of alerts in the radar view and at '
        // 'the set point. Press the badge to open the alert list. The list '
        // 'groups alerts by kind, says if each alert is at the set point or in '
        'The alert badge shows the number of alerts in the radar view and at '
        'the set point. Press the badge to open the alert details when one '
        'alert is shown, or the alert list when more than one alert is shown. '
        'The list groups alerts by kind, says if each alert is at the set point or in '
        'the radar view, and shows the distance from the set point for an '
        'alert that is away from it. Show on map closes the list and marks '
        'the alert on the radar; Clear highlight removes the mark. An alert '
        'with no map area is marked at the set point. If alert areas overlap '
        'where you press, a short list lets you pick the alert.\n\n'
        // FB Changed (20261230): the legend moved off the radar into the space
        // with the frame time and last update, and names the colors as well as
        // the line patterns. The old lines are kept, commented, for history.
        // 'Warning outlines are solid, watch outlines are dashed, and advisory, '
        // 'statement and other outlines are short dashes, so the lines do not '
        // 'depend on color alone. A short legend on the radar names the line '
        // 'patterns.',
        'Warning outlines are solid, watch outlines are dashed, and advisory, '
        'statement and other outlines are short dashes, so the lines do not '
        'depend on color alone. A short legend beside the frame time and last '
        'update names the colors and line patterns, so it never covers the '
        'radar.',
  ),
  'tile_satellite': HelpTopic(
    title: 'Satellite tile',
    body: 'A satellite cloud loop from the selected satellite source. Press '
        'the tile for a large view.\n\n'
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'Options: Frames sets how many frames to show (0 means all), and Loop '
        // 'speed sets the wait between frames.',
        'Options: Frames sets how many frames to show (0 means all), and Loop '
        'speed sets the wait between frames.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_cyclone': HelpTopic(
    title: 'Tropical storms tile',
    body: 'Active tropical storms for the whole region, from the configured '
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final line is kept, commented, for history.
        // 'storm sources, with position, strength and the last time of data.',
        'storm sources, with position, strength and the last time of data.\n\n'
        'The tile shows the storms within 2500 km of its location. In the '
        'layout editor, Location sets the latitude and longitude for this '
        'tile. Clear both to use the default location in Settings.',
  ),
  'tile_air': HelpTopic(
    title: 'Air quality tile',
    // FB Changed (20261227): the tile picks the nearest station with a PM
    // sensor, shows PM10, and says "No reading" when no PM value is present.
    // The old first lines are kept, commented, for history.
    // body: 'The nearest OpenAQ station, with PM2.5 and PM10 values and an air '
    //     'quality band.\n\n'
    // FB Changed (20261227): the tile tries the nearest PM stations for a
    // current reading and ignores readings older than 24 hours. The earlier
    // wording is kept, commented, for history.
    // body: 'The nearest OpenAQ station within 25 km that has a PM2.5 or PM10 '
    //     'sensor, with the PM2.5 and PM10 values and an air quality band. The '
    //     'large value is PM2.5. PM10 shows on the next line. If there is no '
    //     'PM2.5 value, the large value is PM10. If there is no PM value, the '
    //     'tile shows No reading.\n\n'
    body: 'The nearest OpenAQ station within 25 km that has a current PM2.5 '
        'or PM10 reading, with the values and an air quality band. A reading '
        'older than 24 hours does not count. The large value is PM2.5. PM10 '
        'shows on the next line. If there is no PM2.5 value, the large value '
        'is PM10. If there is no PM value, the tile shows No reading.\n\n'
        // FB Changed (20261226): the tile now names the layout editor location
        // controls. The old final lines are kept, commented, for history.
        // 'This tile needs the free OpenAQ key in Settings, Station and '
        // 'credentials. Press the i button next to the OpenAQ key for how to '
        // 'get one.',
        'This tile needs the free OpenAQ key in Settings, Station and '
        'credentials. Press the i button next to the OpenAQ key for how to '
        'get one.\n\n'
        'In the layout editor, Location sets the latitude and longitude for '
        'this tile. Clear both to use the default location in Settings.',
  ),
  'tile_clock': HelpTopic(
    title: 'Clock tile',
    // FB Changed (20261216): the clock tile now ticks every second and the
    // Seconds option shows live seconds. The old body is kept, commented, for
    // history.
    // body: 'The local time and date.\n\n'
    //     'Option: Seconds shows or hides the seconds. The 12 or 24 hour clock '
    //     'and the date style come from Settings, Time and date.',
    body: 'The local time and date.\n\n'
        'Option: Seconds shows or hides the seconds on the clock tile. The '
        'clock tile ticks every second. The top clock always shows seconds. '
        'The 12 or 24 hour clock and the date style come from Settings, Time '
        'and date.',
  ),
  'tile_status': HelpTopic(
    title: 'Source status tile',
    body: 'The state of every data source, the same list as Source health in '
        'Settings. It shows the state and the message of each source.',
  ),
  'tile_spacer': HelpTopic(
    title: 'Spacer tile',
    body: 'The Spacer tile shows nothing. It holds empty space on the page.\n\n'
        'To end a row, add a Spacer with W 12. It takes a full row, so the '
        'next tile starts on the row below.\n\n'
        'To make a gap, add a Spacer with a smaller W or H. The tiles after '
        'it move along by its width or down by its height.\n\n'
        'A Spacer has no title, no time and no options. Use W and H to size '
        'it, and the arrows to move it in the list.',
  ),
  // FB Changed (20261220): help for the new ISS spotting tile.
  'tile_iss': HelpTopic(
    title: 'ISS spotting tile',
    body: 'Visible passes of the International Space Station for the next '
        'days. The app calculates the passes on this device from the official '
        'orbit record from CelesTrak (NORAD 25544) and saves that record for '
        // FB Changed (20261224): the filter now follows NASA Spot the
        // Station and the text names the magnitude. The old lines are kept,
        // commented, for history.
        // 'six hours. A pass is listed only when the station is in sunlight, '
        // 'the sky is at least civil twilight dark (the Sun is 6 degrees or more '
        // 'below the horizon), and the highest point is 10 degrees or more above '
        // 'the horizon.\n\n'
        'six hours. A pass is listed for each sunlit part of the pass above '
        '5 degrees. At the highest point of that visible part, the Sun must '
        'be 6 degrees or more below the horizon (civil twilight or darker). '
        'This follows the NASA Spot the Station app.\n\n'
        // FB Changed (20261224): explains the numbers shown for each pass.
        'Time is the local time when the visible part starts. Visible time '
        'is how long the station is in sunlight and more than 5 degrees '
        'above the horizon. This is not the full time above the horizon at '
        // FB Changed (20261224): clearer wording for Max height. The old line
        // is kept, commented, for history.
        // '0 degrees. Max height is the highest point of the visible part, in '
        '0 degrees. Max height is the height of the highest point, in '
        'degrees above the horizon. Appears and Disappears show the compass '
        'direction and the height above the horizon at the start and end. '
        'Highest point is the local time of that maximum height.\n\n'
        // FB Changed (20261224): explains the calculated visual magnitude.
        'Each pass also shows its calculated visual magnitude (V mag) at the '
        'highest visible point. It uses a simple sunlit sphere model with '
        'the standard ISS magnitude of -1.8 at 1000 km and a 90 degree '
        'phase angle.\n\n'
        // FB Changed (20261221): the dashboard ISS tile no longer opens the
        // full pass list on a tap. The old help lines are kept, commented, for
        // history.
        /*
        'The tile shows the next visible pass. Press the tile for the full '
        'list, with the start time, the highest point, where it appears and '
        'disappears, the peak time and how long it is visible.\n\n'
        */
        // FB Changed (20261224): the tile now shows the pass list and the count
        // button. The old lines are kept, commented, for history.
        // 'The tile shows the next visible pass. The full list, with the start '
        // 'time, the highest point, where it appears and disappears, the peak '
        // 'time and how long it is visible, opens from the ISS location and days '
        // 'button in the layout editor.\n\n'
        // FB Changed (20261224): the count button no longer says "many". The
        // old lines are kept, commented, for history.
        // 'The tile shows the next visible pass. When more than one pass is '
        // 'ahead, the tile shows a button with the number of upcoming passes, '
        // 'like "3 many upcoming". Press it to switch the tile text to the pass '
        // 'list. The globe map stays on the tile. Press Next pass on the tile to '
        // 'return to the next pass details. With one pass the tile shows its '
        // 'details only.\n\n'
        'The tile shows the next visible pass. When more than one pass is '
        'ahead, the tile shows a button with the number of upcoming passes, '
        'like "3 upcoming". Press it to switch the tile text to the pass '
        'list. The globe map stays on the tile. Press Next pass on the tile to '
        'return to the next pass details. With one pass the tile shows its '
        'details only.\n\n'
        'The full list is also in the ISS location and days dialog, opened '
        'from the layout editor. That dialog sets Days ahead, the optional '
        'location and the default tile view: Next pass or Pass list.\n\n'
        // FB Changed (20261224): the default view is also in Settings.
        'The default tile view is also in Settings, Look and layout, as '
        'Start ISS tile with pass list.\n\n'
        // FB Changed (20261221): the tile now has a countdown, a passing
        // station icon and a ground track map with day and night.
        'The tile has a countdown to the next visible pass. More than 24 '
        'hours before the pass, it shows days, hours and minutes. Under 24 '
        'hours before, it shows hours, minutes and seconds. When the pass '
        'starts, the countdown counts up from the start time until the pass '
        'ends. Then it counts down to the next pass.\n\n'
        // FB Changed (20261225): the map is a globe now, centered on the
        // station. The old lines are kept, commented, for history.
        // 'A small station icon crosses the top right corner of the tile. A '
        // 'world map shows where the station is now, its ground track, your '
        // 'point, and the day and night sides of the Earth. About 10 minutes '
        'A small station icon crosses the top right corner of the tile. A '
        'globe shows where the station is now, its ground track, your point, '
        'and the day and night sides of the Earth. The globe is centered on '
        'the station and shows the real shape of the Earth without the '
        // FB Changed (20261225): the globe now has country borders. The old
        // line is kept, commented, for history.
        // 'stretch of a flat map. About 10 minutes '
        'stretch of a flat map. A light country border outlines the countries '
        'for reference. About 10 minutes '
        // FB Changed (20261221): the map is always on the tile, not only when
        // no pass is overhead. The old lines are kept, commented, for history.
        // 'before a pass, the visible part of the path is yellow. The map is '
        // 'shown when no pass is overhead.\n\n'
        // FB Changed (20261224): the map caption tells the map view apart. The
        // old line is kept, commented, for history.
        // 'before a pass, the visible part of the path is yellow. The map stays '
        // 'on the tile at all times.\n\n'
        'before a pass, the visible part of the path is yellow. The map stays '
        'on the tile at all times. The caption below the map says Current ISS '
        'position. About 10 minutes before a pass, when the visible path is '
        'yellow, the caption says Upcoming spotting. While the pass is in view '
        'it says Spotting now.\n\n'
        // FB Changed (20261224): the one column tile keeps the caption and
        // the text readable, wraps the words and scrolls.
        // FB Changed (20261224): the one column tile now puts the words first
        // on a short tile with a Map below sign, and each value stays whole.
        // The old paragraph is kept, commented, for history.
        // 'In a one column tile the map sits above the text. The caption and '
        // 'the text keep a readable size and wrap onto more lines. When the '
        // 'text is taller than the tile, scroll inside the tile to see the '
        // 'rest.\n\n'
        // FB Changed (20261224): each value also scales down as one piece on
        // the smallest window, and a short tile puts the tile text first in
        // both views. The old lines are kept, commented, for history.
        // 'In a one column tile the caption and the text keep a readable size '
        // 'and wrap onto more lines. Each value, such as the maximum height or '
        // 'the pass direction, stays whole and the text wraps only between '
        // 'values. On a tile two rows high the next pass comes first, and a Map '
        // 'below sign shows that scrolling leads to the caption and the map. On '
        // 'a taller tile the map sits above the text. When the text is taller '
        // 'than the tile, scroll inside the tile to see the rest.\n\n'
        // FB Changed (20261224): the one column paragraph now says that the
        // direction wraps after the arrow on the smallest window, that the
        // count and caption wrap by words, and that the Map below sign hides
        // at the end where the map and caption are in view. The old lines are
        // kept, commented, for history.
        // 'In a one column tile the caption and the text keep a readable size '
        // 'and wrap onto more lines. Each value, such as the maximum height or '
        // 'the pass direction, stays whole and scales down as one piece when '
        // 'it is too wide. On a tile two rows high the tile text comes first, '
        // 'and a Map below sign shows that scrolling leads to the caption and '
        // 'the map. On a taller tile the map sits above the text. When the '
        // 'text is taller than the tile, scroll inside the tile to see the '
        // 'rest.\n\n'
        'In a one column tile the caption and the text keep a readable size '
        'and wrap onto more lines. Each value, such as the maximum height or '
        'the pass direction, stays whole and scales down as one piece when '
        'it is too wide. On the smallest window the direction wraps after '
        'the arrow. The pass list count and the map caption wrap by words '
        'and scale a long word down instead of splitting it. On a tile two '
        'rows high the tile text comes first, and a Map below sign shows '
        'that scrolling leads to the caption and the map. The sign hides at '
        'the end of the scroll, where the map and its caption are in view. '
        'On a taller tile the map sits above the text. When the text is '
        'taller than the tile, scroll inside the tile to see the rest.\n\n'
        // FB Changed (20261225): on a narrow tile the countdown wraps between
        // its values at a larger Text size, so it changes with the Text size
        // instead of staying the same fitted line.
        'In a one column tile the countdown stays on one line at the normal '
        'Text size and below, and scales down as one piece. With a larger '
        'Text size it wraps between its values.\n\n'
        // FB Changed (20261225): the map fills the room above its caption in
        // the wide and tall tiles, and the Text size changes the next pass
        // details there too. The details fit the space at the normal Text
        // size and below, and scroll at a larger Text size. The old lines are
        // kept, commented, for history.
        // 'In the wide and tall tiles the world map fills the room above its '
        // 'caption. The next pass details keep their own size and scroll inside '
        // 'the tile when they are taller than the space. The tile Text size '
        // 'changes the next pass details: the labels, the countdown, the max '
        // 'height value and the pass list.\n\n'
        // FB Changed (20261225): the map is a globe now. The old line is
        // kept, commented, for history.
        // 'In the wide and tall tiles the world map fills the room above its '
        'In the wide and tall tiles the globe fills the room above its '
        'caption. The next pass details fit the space at the normal Text size '
        'and below. With a larger Text size, the next pass details keep their '
        'own size and scroll inside the tile when they are taller than the '
        'space. The tile Text size changes the next pass details: the labels, '
        'the countdown, the max height value and the pass list.\n\n'
        // FB Changed (20261224): the default days value changed from 7 to 10
        // to match NASA Spot the Station. The old lines are kept, commented,
        // for history.
        // 'In the dialog, Days ahead sets the length of the list (1 to 14, '
        // 'default 7). Latitude and Longitude are optional: leave both blank to '
        'In the dialog, Days ahead sets the length of the list (1 to 14, '
        'default 10). Latitude and Longitude are optional: leave both blank to '
        'use the weather station location, or enter a point to check passes '
        // FB Changed (20261220): the old last line is kept, commented, for
        // history. The layout editor button note follows it.
        // 'for another place. Use station location clears the custom point.',
        // FB Changed (20261222): the button is named Use Settings location now,
        // because the location can come from the latitude and longitude fields
        // without a station. The old line is kept, commented, for history.
        // 'for another place. Use station location clears the custom point.\n\n'
        'for another place. Use Settings location clears the custom point.'
        '\n\n'
        'In the layout editor, the ISS tile row has an ISS location and days '
        'button. It opens this same dialog, so the override is easy to reach '
        // FB Changed (20261226): the tile options belong to the tile, and a
        // tile without a point asks for a location. The old final line is
        // kept, commented, for history.
        // 'on a touch screen.',
        'on a touch screen. The tile keeps its own location and days; these '
        'settings do not change Settings. A tile with no location asks for a '
        'location on the tile.',
  ),
  // FB Changed (20261225): help for the new Santa tracker tile.
  'tile_santa': HelpTopic(
    title: 'Santa tracker tile',
    // FB Changed (20261225): the Santa map is a globe now, with a bird's-eye
    // view of the North Pole at the pole. The old line is kept, commented,
    // for history.
    // body: 'Santa Claus on a world map. Before the trip starts, the tile '
    // FB Changed (20261225): at the North Pole the globe now zooms in on the
    // Arctic. The old active lines are kept, commented, for history.
    // body: 'Santa Claus on a globe. At the North Pole before and after the '
    //     'trip, the globe shows a bird\'s-eye view centered on the North Pole. '
    //     'During the trip the globe is centered on Santa and shows the real '
    //     'shape of the Earth without the stretch of a flat map. Before the '
    body: 'Santa Claus on a globe. At the North Pole before and after the '
        'trip, the globe is zoomed in on the Arctic and shows the North Pole '
        'from above. During the trip the globe is centered on Santa and shows '
        'the real shape of the Earth without the stretch of a flat map. '
        'Before the trip starts, the tile '
        // FB Changed (20261225): this old line repeated the words now in the
        // line above. It is kept, commented, for history.
        // 'trip starts, the tile '
        'shows Santa at the North Pole with a countdown to takeoff. The trip '
        'starts at 10:00 UTC on 24 December, when 25 December begins in the '
        'first time zone (UTC+14). The trip lasts 25 hours, until 11:00 UTC '
        'on 25 December. During the trip the tile shows Santa where he is '
        'now, the city he is in or the next city, a countdown to his arrival '
        'or departure, and the presents delivered. After the trip the tile '
        'shows Santa back at the North Pole with the presents delivered.\n\n'
        // FB Changed (20261225): the globe now has country borders. The old
        // line is kept, commented, for history.
        // 'The map shows the day and night sides of the Earth, the trail of the '
        'The map shows the day and night sides of the Earth with a light '
        'country border for reference, the trail of the '
        'trip so far and a red Santa marker. The caption below the map says '
        'North Pole, In and the city name, or On the way to and the city '
        'name.\n\n'
        // FB Changed (20261225): the map now fills all the room the words do
        // not need on every tile shape, and it sits above the words on a short
        // one column tile. The old line is kept, commented, for history.
        // 'The map fills all the room the words do not need.\n\n'
        'The map fills all the room the words do not need. The words take '
        'only the room they need, so the map gets the rest. On a short one '
        'column tile the map sits above the words.\n\n'
        // FB Changed (20261225): the tile now gives the clock time he leaves
        // the city and the time he arrives at the next city. The times use
        // your clock. The old lines are kept, commented, for history.
        // 'The clock time he leaves a city shows under the location, beside '
        // 'the next city. On the way, the clock time he arrives at the next '
        // 'city shows beside the region.\n\n'
        'The time he leaves a city shows under the location. The time he '
        'arrives at the next city shows beside the next city, or beside the '
        'region on the way. The times use your clock.\n\n'
        // FB Changed (20261225): the tile now says the time until Santa
        // reaches the latitude and longitude in use.
        'When a latitude and longitude is in use, the tile says the time '
        'until Santa reaches it, for example Santa reaches 40.71, -74.01 in '
        '2h 14m 8s. The time is the closest point of the route ahead to that '
        'place. When Santa stays in the city at that place, the tile says he '
        'is there now. After the trip the line gives the next trip.\n\n'
        'The route and the times come from the Santa Tracker feed used by the '
        'open source Google Santa Tracker web app. NORAD does not publish a '
        'public tracking API. The app saves the route for six hours and asks '
        'for it again at the next refresh or at the next app start. Santa\'s '
        'position, heading and presents are calculated on this device from '
        'the route, so they do not need a new network call every second. If '
        'the feed cannot be reached, the tile uses the saved route, or a '
        'built-in route when there is no saved route.\n\n'
        // FB Changed (20261225): the tile now shows a note when the saved or
        // built-in route is in use.
        'When the tile uses the saved route or the built-in route, a short '
        'note under the values says so.\n\n'
        // FB Changed (20261225): the short one column tile now puts the map
        // above the words. The old lines are kept, commented, for history.
        // 'The tile Text size changes the labels, the countdown and the '
        // 'presents. In a one column tile the words wrap onto more lines and the '
        // 'tile scrolls when the content is taller than the tile. On a short one '
        // 'column tile the words come first and the map follows.\n\n'
        'The tile Text size changes the labels, the countdown and the '
        'presents. In a one column tile the words wrap onto more lines and the '
        'tile scrolls when the content is taller than the tile. On a short one '
        'column tile the map sits above the words.\n\n'
        // FB Changed (20261226): the Santa tile now needs a location only for
        // the arrival line, and it asks for a location when it has none. The
        // old final lines are kept, commented, for history.
        // 'The tile has no options. Use W and H in the layout editor to size '
        // 'it.',
        'The tile needs a location only to show how long until Santa reaches '
        'that place. In the layout editor, Location sets the latitude and '
        'longitude for this tile. Clear both to use the default location in '
        'Settings. A tile with no location asks for a location on the tile. '
        'Use W and H in the layout editor to size it.',
  ),
  // FB Changed (20261226): added a final location note to every location
  // tile help topic through the shared tile controls topic. The old bodies
  // stay, commented above, for history.
};
