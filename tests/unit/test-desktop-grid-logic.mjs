import test from "node:test";
import assert from "node:assert/strict";
import { loadLib } from "./load-lib.mjs";

const DesktopGrid = loadLib("DesktopGridLogic.js");

test("reconcileAppOrder preserves custom order, drops uninstalled apps without gaps, and appends new apps alphabetically", () => {
  const installed = [
    { id: "zeta.desktop", name: "Zeta" },
    { id: "brave-browser", name: "Brave" },
    { id: "kitty", name: "Kitty" },
    { id: "alpha", name: "Alpha" },
    { id: "BRAVE-BROWSER.desktop", name: "Brave Duplicate" }
  ];

  const saved = ["kitty.desktop", "removed-app", "brave-browser", "kitty"];
  const res = DesktopGrid.reconcileAppOrder(saved, installed);

  assert.deepEqual(res.orderedIds, ["kitty", "brave-browser", "alpha", "zeta"]);
  assert.deepEqual(
    res.orderedApps.map((a) => a.name),
    ["Kitty", "Brave", "Alpha", "Zeta"]
  );

  const indexMap = DesktopGrid.indexMapFromOrder(res.orderedIds);
  assert.equal(indexMap.kitty, 0);
  assert.equal(indexMap["brave-browser"], 1);
  assert.equal(indexMap.alpha, 2);
  assert.equal(indexMap.zeta, 3);
});

test("moveAppInOrder compacts and shifts apps cleanly across positions and pages without mutation", () => {
  const start = ["a", "b", "c", "d", "e"];
  const forward = DesktopGrid.moveAppInOrder(start, 0, 3);
  assert.deepEqual(forward, ["b", "c", "d", "a", "e"]);
  assert.deepEqual(start, ["a", "b", "c", "d", "e"]);

  const backward = DesktopGrid.moveAppInOrder(forward, 4, 1);
  assert.deepEqual(backward, ["b", "e", "c", "d", "a"]);

  // Out-of-bounds clamping stays safe.
  assert.deepEqual(DesktopGrid.moveAppInOrder(start, 0, 99), ["b", "c", "d", "e", "a"]);
  assert.deepEqual(DesktopGrid.moveAppInOrder(start, 4, -5), ["e", "a", "b", "c", "d"]);
  assert.deepEqual(DesktopGrid.moveAppInOrder(start, 2, 2), start);
});

test("computeGridMetrics computes responsive screen geometry and guards extreme margins", () => {
  const m1080 = DesktopGrid.computeGridMetrics(1920, 1080, {
    desktopAppsColumns: 6,
    desktopAppsRows: 4,
    desktopAppsIconSizePercent: 5.2,
    desktopAppsMarginTopPercent: 7.0,
    desktopAppsMarginBottomPercent: 7.0,
    desktopAppsMarginLeftPercent: 6.0,
    desktopAppsMarginRightPercent: 6.0,
    desktopAppsTileStyle: "clean"
  });
  assert.equal(m1080.columns, 6);
  assert.equal(m1080.rows, 4);
  assert.equal(m1080.pageCapacity, 24);
  assert.equal(m1080.gridWidth, m1080.cellWidth * 6);
  assert.equal(m1080.gridHeight, m1080.cellHeight * 4);
  assert.ok(m1080.iconSize >= 48 && m1080.iconSize <= 64);

  // Equal left/right and top/bottom margins keep the grid centered within <= 1px.
  const rightGap1080 = m1080.screenWidth - (m1080.gridOffsetX + m1080.gridWidth);
  const bottomGap1080 = m1080.screenHeight - (m1080.gridOffsetY + m1080.gridHeight);
  assert.ok(Math.abs(m1080.gridOffsetX - rightGap1080) <= 1);
  assert.ok(Math.abs(m1080.gridOffsetY - bottomGap1080) <= 1);

  const m1600 = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsMarginTopPercent: 4.0,
    desktopAppsMarginBottomPercent: 4.0,
    desktopAppsMarginLeftPercent: 2.0,
    desktopAppsMarginRightPercent: 2.0
  });
  assert.equal(m1600.gridOffsetX, m1600.screenWidth - (m1600.gridOffsetX + m1600.gridWidth));
  assert.equal(m1600.gridOffsetY, m1600.screenHeight - (m1600.gridOffsetY + m1600.gridHeight));

  // Focus/hover tile box wraps snugly around icon + label rather than filling giant cells.
  assert.ok(m1080.tileWidth < m1080.cellWidth);
  assert.ok(m1080.tileHeight < m1080.cellHeight);
  assert.ok(m1080.tileWidth > m1080.iconSize);
  assert.ok(m1080.tileHeight > m1080.iconSize);

  const tight = DesktopGrid.computeGridMetrics(1920, 1080, {
    desktopAppsColumns: 6,
    desktopAppsRows: 4,
    desktopAppsIconSizePercent: 5.2,
    desktopAppsTilePaddingPercent: 0,
    desktopAppsTileStyle: "iconOnly"
  });
  const roomy = DesktopGrid.computeGridMetrics(1920, 1080, {
    desktopAppsColumns: 6,
    desktopAppsRows: 4,
    desktopAppsIconSizePercent: 5.2,
    desktopAppsTilePaddingPercent: 90,
    desktopAppsTileStyle: "iconOnly"
  });
  assert.ok(tight.tileWidth < m1080.tileWidth);
  assert.ok(roomy.tileWidth > tight.tileWidth);
  assert.ok(roomy.tileWidth <= roomy.cellWidth - 6);
  assert.ok(roomy.tileHeight <= roomy.cellHeight - 6);

  // Focus area is ALWAYS square across all tile styles, grid aspect ratios, and paddings.
  assert.equal(m1080.tileWidth, m1080.tileHeight);
  assert.equal(tight.tileWidth, tight.tileHeight);
  assert.equal(roomy.tileWidth, roomy.tileHeight);
  for (const style of ["clean", "glass", "iconOnly"]) {
    for (const [cols, rows] of [[16, 2], [2, 10], [6, 4], [8, 5]]) {
      for (const pad of [0, 28, 120, 300]) {
        const gm = DesktopGrid.computeGridMetrics(1920, 1080, {
          desktopAppsColumns: cols,
          desktopAppsRows: rows,
          desktopAppsTileStyle: style,
          desktopAppsTilePaddingPercent: pad
        });
        assert.equal(gm.tileWidth, gm.tileHeight, `Expected square tile for ${style} ${cols}x${rows} pad=${pad}`);
        assert.ok(gm.tileWidth <= gm.cellWidth - 6 || gm.tileWidth === gm.iconSize);
        assert.ok(gm.tileHeight <= gm.cellHeight - 6 || gm.tileHeight === gm.iconSize);
      }
    }
  }

  // 4K screen scales proportionally.
  const m4k = DesktopGrid.computeGridMetrics(3840, 2160, {
    desktopAppsColumns: 6,
    desktopAppsRows: 4,
    desktopAppsIconSizePercent: 5.2,
    desktopAppsTileStyle: "clean"
  });
  assert.ok(m4k.iconSize > m1080.iconSize * 1.8);

  // Extreme margins still preserve usable viewport >= 160x160.
  const cramped = DesktopGrid.computeGridMetrics(800, 600, {
    desktopAppsMarginTopPercent: 40,
    desktopAppsMarginBottomPercent: 40,
    desktopAppsMarginLeftPercent: 40,
    desktopAppsMarginRightPercent: 40
  });
  assert.ok(cramped.usableWidth >= 160);
  assert.ok(cramped.usableHeight >= 160);
});

test("slotPosition and slotIndexAtPoint round-trip across horizontal pages and vertical scroll", () => {
  const metrics = DesktopGrid.computeGridMetrics(1920, 1080, {
    desktopAppsColumns: 6,
    desktopAppsRows: 4
  });
  assert.equal(DesktopGrid.computePageCount(50, 6, 4), 3);
  assert.equal(DesktopGrid.computePageCount(0, 6, 4), 1);

  // Horizontal mode: slot 25 is Page 1, row 0, col 1.
  const hPos = DesktopGrid.slotPosition(25, metrics, "horizontal");
  assert.equal(hPos.page, 1);
  assert.equal(hPos.row, 0);
  assert.equal(hPos.col, 1);
  assert.equal(hPos.x, metrics.gridWidth + metrics.cellWidth);
  assert.equal(hPos.y, 0);

  const hitH = DesktopGrid.slotIndexAtPoint(
    metrics.cellWidth + 10,
    10,
    metrics,
    "horizontal",
    1,
    0,
    50
  );
  assert.equal(hitH, 25);

  // Clicking empty trailing area on the last page clamps to totalCount - 1.
  const hitLast = DesktopGrid.slotIndexAtPoint(
    metrics.gridWidth - 5,
    metrics.gridHeight - 5,
    metrics,
    "horizontal",
    2,
    0,
    50
  );
  assert.equal(hitLast, 49);

  // Vertical mode: slot 25 is row 4, col 1.
  const vPos = DesktopGrid.slotPosition(25, metrics, "vertical");
  assert.equal(vPos.page, 0);
  assert.equal(vPos.row, 4);
  assert.equal(vPos.col, 1);
  assert.equal(vPos.x, metrics.cellWidth);
  assert.equal(vPos.y, 4 * metrics.cellHeight);

  // Hit-testing with vertical scroll offset finds row 4 cleanly.
  const scrollY = 2 * metrics.cellHeight;
  const hitV = DesktopGrid.slotIndexAtPoint(
    metrics.cellWidth + 12,
    2 * metrics.cellHeight + 12,
    metrics,
    "vertical",
    0,
    scrollY,
    50
  );
  assert.equal(hitV, 25);

  const vContentH = DesktopGrid.computeVerticalContentHeight(50, metrics);
  assert.equal(vContentH, 9 * metrics.cellHeight);
});

test("edgeAutoScrollDirection and pageFromContentX handle page turning and edge scrolling", () => {
  assert.equal(DesktopGrid.edgeAutoScrollDirection(10, 200, 1200, 700, "horizontal", 64), -1);
  assert.equal(DesktopGrid.edgeAutoScrollDirection(1180, 200, 1200, 700, "horizontal", 64), 1);
  assert.equal(DesktopGrid.edgeAutoScrollDirection(600, 200, 1200, 700, "horizontal", 64), 0);

  assert.equal(DesktopGrid.edgeAutoScrollDirection(600, 15, 1200, 700, "vertical", 64), -1);
  assert.equal(DesktopGrid.edgeAutoScrollDirection(600, 680, 1200, 700, "vertical", 64), 1);
  assert.equal(DesktopGrid.edgeAutoScrollDirection(600, 350, 1200, 700, "vertical", 64), 0);

  assert.equal(DesktopGrid.pageFromContentX(0, 1000, 3), 0);
  assert.equal(DesktopGrid.pageFromContentX(980, 1000, 3), 1);
  assert.equal(DesktopGrid.pageFromContentX(9999, 1000, 3), 2);
  assert.equal(DesktopGrid.pageFromContentX(-200, 1000, 3), 0);
});

test("computeGridMetrics reserves centered search bar geometry with zero overlap", () => {
  const withoutSearch = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsSearchEnabled: false,
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4,
    desktopAppsMarginLeftPercent: 2,
    desktopAppsMarginRightPercent: 2
  });
  assert.equal(withoutSearch.searchEnabled, false);
  assert.equal(withoutSearch.searchBarHeight, 0);
  assert.equal(withoutSearch.searchBarWidth, 0);

  const withSearch = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsSearchEnabled: true,
    desktopAppsSearchTopOffsetPercent: 8.0,
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4,
    desktopAppsMarginLeftPercent: 2,
    desktopAppsMarginRightPercent: 2
  });
  assert.equal(withSearch.searchEnabled, true);
  assert.ok(withSearch.searchBarHeight >= 34 && withSearch.searchBarHeight <= 48);
  assert.ok(withSearch.searchBarWidth >= 180 && withSearch.searchBarWidth <= withSearch.gridWidth);
  // Search pill honors desktopAppsSearchTopOffsetPercent, stays horizontally centered,
  // and keeps the resting app grid below it with zero overlap.
  assert.equal(withSearch.searchBarY, 80);
  assert.ok(withSearch.gridOffsetY >= withSearch.searchBarY + withSearch.searchBarHeight + withSearch.searchBarGap);
  assert.ok(withSearch.gridOffsetY + withSearch.gridHeight <= withSearch.screenHeight - withSearch.marginBottom + 1);
  const searchRightGap = withSearch.screenWidth - (withSearch.searchBarX + withSearch.searchBarWidth);
  assert.ok(Math.abs(withSearch.searchBarX - searchRightGap) <= 1);

  // Increasing top offset shifts the search pill further down smoothly.
  const lowerSearch = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsSearchEnabled: true,
    desktopAppsSearchTopOffsetPercent: 18.0,
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4
  });
  assert.equal(lowerSearch.searchBarY, 180);
  assert.ok(lowerSearch.gridOffsetY > withSearch.gridOffsetY);

  // Bottom search pill places search bar near the bottom edge with zero overlap
  // against the grid (and reserves space for bottom horizontal page dots too).
  const bottomSearch = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsScrollDirection: "horizontal",
    desktopAppsSearchEnabled: true,
    desktopAppsSearchPosition: "bottom",
    desktopAppsSearchTopOffsetPercent: 5.0,
    desktopAppsPageIndicatorPosition: "bottom",
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4
  });
  assert.equal(bottomSearch.searchPosition, "bottom");
  assert.equal(bottomSearch.searchBarY, 1000 - bottomSearch.searchBarHeight - 50);
  assert.ok(bottomSearch.gridOffsetY + bottomSearch.gridHeight <= bottomSearch.searchBarY - bottomSearch.searchBarGap - 30 + 1);

  // Top page indicator + top search bar reserves clean space for both with zero overlap.
  const topBoth = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsScrollDirection: "horizontal",
    desktopAppsSearchEnabled: true,
    desktopAppsSearchPosition: "top",
    desktopAppsSearchTopOffsetPercent: 4.0,
    desktopAppsPageIndicatorPosition: "top",
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4
  });
  assert.equal(topBoth.pageIndicatorPosition, "top");
  assert.ok(topBoth.gridOffsetY >= topBoth.searchBarY + topBoth.searchBarHeight + topBoth.searchBarGap + 30);

  // Vertical left scrollbar position propagates cleanly.
  const leftScroll = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsScrollDirection: "vertical",
    desktopAppsScrollbarPosition: "left"
  });
  assert.equal(leftScroll.scrollbarPosition, "left");

  // Live filtering ranks direct/keyword matches cleanly while preserving custom order when empty.
  const AppSearch = loadLib("AppSearch.js");
  const apps = [
    { id: "brave-browser", name: "Brave Web Browser", entry: { id: "brave-browser", name: "Brave Web Browser", keywords: ["internet"] } },
    { id: "kitty", name: "Kitty", entry: { id: "kitty", name: "Kitty", genericName: "Terminal" } },
    { id: "org.kde.kdenlive", name: "Kdenlive", entry: { id: "org.kde.kdenlive", name: "Kdenlive", comment: "Video Editor" } },
    { id: "org.gnome.calculator", name: "Calculator", entry: { id: "org.gnome.calculator", name: "Calculator" } }
  ];
  const slots = { kitty: 0, "org.gnome.calculator": 1, "brave-browser": 2, "org.kde.kdenlive": 3 };
  assert.deepEqual(
    DesktopGrid.filterAppOrder(apps, slots, "", AppSearch.fuzzyScore),
    ["kitty", "org.gnome.calculator", "brave-browser", "org.kde.kdenlive"]
  );
  assert.deepEqual(
    DesktopGrid.filterAppOrder(apps, slots, "br", AppSearch.fuzzyScore),
    ["brave-browser"]
  );
  assert.deepEqual(
    DesktopGrid.filterAppOrder(apps, slots, "video", AppSearch.fuzzyScore),
    ["org.kde.kdenlive"]
  );
  assert.deepEqual(
    DesktopGrid.filterAppOrder(apps, slots, "k", AppSearch.fuzzyScore),
    ["kitty", "org.kde.kdenlive"]
  );
  assert.deepEqual(
    DesktopGrid.filterAppOrder(apps, slots, "no-match-xyz", AppSearch.fuzzyScore),
    []
  );
});

test("hitTestTileIndex matches centered tile cards across vertical scroll and horizontal pages and misses gutters", () => {
  const m = DesktopGrid.computeGridMetrics(1600, 1000, {
    desktopAppsColumns: 6,
    desktopAppsRows: 5,
    desktopAppsSearchEnabled: true,
    desktopAppsSearchTopOffsetPercent: 3.5,
    desktopAppsMarginTopPercent: 4,
    desktopAppsMarginBottomPercent: 4,
    desktopAppsMarginLeftPercent: 2,
    desktopAppsMarginRightPercent: 2
  });

  // Vertical mode: full-height viewport with topPad = m.gridOffsetY.
  const slot0CenterX = m.gridOffsetX + m.cellWidth / 2;
  const slot0CenterY = m.gridOffsetY + m.cellHeight / 2;
  assert.equal(
    DesktopGrid.hitTestTileIndex(slot0CenterX, slot0CenterY, m, "vertical", 0, 0, m.gridOffsetY, m.gridOffsetX, 0, m.gridWidth, 1000, 10),
    0
  );

  // Clicking empty gutter inside cell 0 (outside tileCard box) returns -1.
  assert.equal(
    DesktopGrid.hitTestTileIndex(m.gridOffsetX + 2, m.gridOffsetY + 2, m, "vertical", 0, 0, m.gridOffsetY, m.gridOffsetX, 0, m.gridWidth, 1000, 10),
    -1
  );

  // Scrolled down by 1 row in vertical mode: same screen point now hits slot 6 (row 1, col 0).
  assert.equal(
    DesktopGrid.hitTestTileIndex(slot0CenterX, slot0CenterY, m, "vertical", 0, m.cellHeight, m.gridOffsetY, m.gridOffsetX, 0, m.gridWidth, 1000, 10),
    6
  );

  // Horizontal paged mode: Page 1 (contentX = m.gridWidth) hits slot 30 at top-left cell center.
  assert.equal(
    DesktopGrid.hitTestTileIndex(slot0CenterX, slot0CenterY, m, "horizontal", m.gridWidth, 0, 0, m.gridOffsetX, m.gridOffsetY, m.gridWidth, m.gridHeight, 40),
    30
  );

  // Out-of-range slot returns -1.
  assert.equal(
    DesktopGrid.hitTestTileIndex(m.gridOffsetX + 4 * m.cellWidth + m.cellWidth / 2, slot0CenterY, m, "vertical", 0, 0, m.gridOffsetY, m.gridOffsetX, 0, m.gridWidth, 1000, 2),
    -1
  );
});
