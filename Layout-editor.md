---
layout: default
title: Layout editor
---
<!-- FB Changed (20261218): page copied from the GitHub Wiki for GitHub Pages; internal links now use .html page names. -->
# Layout editor

The **Edit layout** button in the top bar opens the layout editor. You can also open it from Settings with **Open layout editor**.

![Layout editor](images/layout-editor.png)

## What you can change

- Add, remove and move tiles.
- Change tile types, titles, sizes and options.
- Add or remove pages.
- Pick a tile in the list, then edit its options on the right.
- Press the **i** button next to a tile for built-in help on that tile.
<!-- FB Changed (20261223): described the grouped tile data picker and its wide scroll bar. -->
- **Tile shows** and **Add tile** open the tile data picker. The list is grouped as **Tempest station data**, **3rd party weather**, **Outer space** and **Dashboard tools**, sorted by name inside each group. The picker and the editor tile list keep a wide scroll bar visible for touch screens.

<!-- FB Changed (20261223): added the tile controls help from the current app help. -->
## Tile controls

- **Arrows** move the tile up or down the list. Tiles fill the page in this order.
- **Tile shows** is the tile type. A new type resets the size, the title and the options to the defaults for that type.
- **Title** is the heading at the top of the tile.
<!-- FB Changed (20261223): W and H use half steps now, from one cell up. The old lines are kept, commented, for history. -->
<!-- - **W** and **H** are the width in grid columns and the height in grid rows. The grid has 12 columns. -->
<!-- - **W** and **H** are the width in grid columns and the height in grid rows, in steps of 0.5. W runs from 0.5 to 12 and H runs from 0.5 to 8. The grid has 12 columns. -->
- **W** and **H** are the width in grid columns and the height in grid rows, in steps of 0.5. In the editor, W runs from 1 to 12 and H runs from 1 to 8. The grid has 12 columns.
- **Text** sets the size of the labels in the tile, from 1 to 12. Step 4 is normal. Each step adds a quarter; 12 is three times normal. It also changes numbers drawn in the pressure gauge, line graph, rain gauge and wind compass.
- **Value** sets the size of the big reading, from 1 to 12, on the temperature, wind, rain and pressure tiles. The big reading fits only its own space, so it does not shrink the labels.
- The rest of the row holds the options for the tile type: switches, number steps, display style and the tile's own unit.

## Save your changes

The editor edits a copy of the current layout. When you save, the copy becomes your own layout. The built-in layouts stay unchanged.

The **Save layout** button sits in the fixed header, so it stays in place while the tile list scrolls. If you try to close with unsaved changes, the app asks first.

<!-- FB Changed (20261223): added the no-tile page rule and layout fill order. -->
A page with no tiles cannot be saved; add a tile or remove the page. Tiles fill the page in their list order, left to right and top to bottom, with no holes. Use a **Spacer** tile to end a row or leave a gap.

## Built-in layouts

- **Console** has three pages: **Main**, **Storms** and **Sky**.
- **Minimal** has one page.

You can pick a layout in Settings under **Look and layout**, or open the layout editor to make your own.

<!-- FB Changed (20261223): added the ISS location and days button note. -->
## ISS spotting tile options

<!-- FB Changed (20261224): the default days value changed from 7 to 10 to match NASA Spot the Station. The old line is kept, commented, for history. -->
<!-- The **ISS spotting** tile row has an **ISS location and days** button. It opens the pass list dialog. **Days ahead** sets the list length from 1 to 14 (default 7). Latitude and Longitude are optional: leave both blank to use the Settings location, or enter a point to check passes for another place. **Use Settings location** clears the custom point. -->
<!-- FB Changed (20261224): the dialog now also sets the default tile view. The old line is kept, commented, for history. -->
<!-- FB Changed (20261224): the count button no longer says "many". The old line is kept, commented, for history. -->
<!-- The **ISS spotting** tile row has an **ISS location and days** button. It opens the pass list dialog. **Days ahead** sets the list length from 1 to 14 (default 10). Latitude and Longitude are optional: leave both blank to use the Settings location, or enter a point to check passes for another place. **Use Settings location** clears the custom point. **Default tile view** sets what the tile shows first when more than one pass is ahead: **Next pass** shows the details and a **x many upcoming** button, and **Pass list** starts with the pass list. Press **Next pass** on the tile to go back to the details. With one pass the tile shows its details. -->
The **ISS spotting** tile row has an **ISS location and days** button. It opens the pass list dialog. **Days ahead** sets the list length from 1 to 14 (default 10). Latitude and Longitude are optional: leave both blank to use the Settings location, or enter a point to check passes for another place. **Use Settings location** clears the custom point. **Default tile view** sets what the tile shows first when more than one pass is ahead: **Next pass** shows the details and a **x upcoming** button, and **Pass list** starts with the pass list. Press **Next pass** on the tile to go back to the details. With one pass the tile shows its details.

<!-- FB Changed (20261224): the ISS tile default view is also in Settings. -->
The same default view is in Settings under **Look and layout** as **Start ISS tile with pass list**.
