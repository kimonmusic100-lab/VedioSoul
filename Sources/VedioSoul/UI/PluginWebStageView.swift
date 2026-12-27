import AppKit
import Observation
import SwiftUI
import WebKit

struct WebMediaHandoffPayload {
  let urls: [URL]
  let title: String?
  let referrer: String?
  let userAgent: String?
  let subtitleURLs: [URL]
  let isLikelyAd: Bool
  let posterURL: String?
}

private enum AdaptiveWebThemeScript {
  static func source(initialMode: String) -> String {
    let safeMode = initialMode == "light" ? "light" : "dark"
    return """
    (function() {
      if (window.__vsThemeInstalled) return;
      window.__vsThemeInstalled = true;
      var MODE_KEY = "__vsCurrentThemeMode";
      window[MODE_KEY] = "\(safeMode)";

      var SKIP_TAGS = {
        SCRIPT: 1, STYLE: 1, IMG: 1, VIDEO: 1, AUDIO: 1, CANVAS: 1,
        IFRAME: 1, NOSCRIPT: 1, LINK: 1, META: 1, PATH: 1, DEFS: 1,
        G: 1, CIRCLE: 1, RECT: 1, POLYGON: 1, POLYLINE: 1, LINE: 1,
        ELLIPSE: 1, USE: 1, CLIPPATH: 1, MASK: 1, LINEARGRADIENT: 1,
        RADIALGRADIENT: 1, STOP: 1, TITLE: 1, HEAD: 1
      };
      var BASE_TAGS = {
        DIV: 1, MAIN: 1, SECTION: 1, ARTICLE: 1, UL: 1, OL: 1, TABLE: 1, TBODY: 1, TR: 1, FORM: 1
      };
      var SURFACE_TAGS = {
        HEADER: 1, NAV: 1, ASIDE: 1, FOOTER: 1
      };

      var observer = null;
      var scanTimer = null;
      var isScanning = false;

      function ensureStyleTag() {
        var style = document.getElementById("__vs_theme_style");
        if (style) return style;
        style = document.createElement("style");
        style.id = "__vs_theme_style";
        style.textContent = [
          'html[data-vs-dark-surface="1"], html[data-vs-dark-surface="1"] body {',
          '  background-color: #0D0E12 !important;',
          '  color: #F1F3F4 !important;',
          '  color-scheme: dark !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-bg="base"] {',
          '  background-color: #0D0E12 !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-bg="surface"] {',
          '  background-color: #14161B !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-bg="elevated"] {',
          '  background-color: #1B1E26 !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-fg="light"] {',
          '  color: #F1F3F4 !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-fg="muted"] {',
          '  color: #B4BAC6 !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-border="1"] {',
          '  border-color: rgba(255, 255, 255, 0.14) !important;',
          '}',
          'html[data-vs-dark-surface="1"] [data-vs-fade="1"] {',
          '  background-image: none !important;',
          '}',
          'html[data-vs-dark-surface="1"] input:not([type="checkbox"]):not([type="radio"]):not([type="range"]),',
          'html[data-vs-dark-surface="1"] textarea,',
          'html[data-vs-dark-surface="1"] select {',
          '  background-color: #181B22 !important;',
          '  color: #F1F3F4 !important;',
          '  border-color: rgba(255, 255, 255, 0.16) !important;',
          '}',
          'html[data-vs-dark-surface="1"] input::placeholder,',
          'html[data-vs-dark-surface="1"] textarea::placeholder {',
          '  color: #8E95A5 !important;',
          '}'
        ].join("\\n");
        var head = document.head || document.documentElement;
        if (head) head.appendChild(style);
        return style;
      }

      function parseRGBA(str) {
        if (!str || str === "transparent") return null;
        var m = str.match(/rgba?\\(\\s*(\\d+(?:\\.\\d+)?)\\s*,\\s*(\\d+(?:\\.\\d+)?)\\s*,\\s*(\\d+(?:\\.\\d+)?)(?:\\s*,\\s*(\\d+(?:\\.\\d+)?))?\\s*\\)/i);
        if (!m) return null;
        var r = parseFloat(m[1]) / 255;
        var g = parseFloat(m[2]) / 255;
        var b = parseFloat(m[3]) / 255;
        var a = m[4] === undefined ? 1 : parseFloat(m[4]);
        if (isNaN(r) || isNaN(g) || isNaN(b) || isNaN(a)) return null;
        var lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        var chroma = Math.max(r, g, b) - Math.min(r, g, b);
        return { r: r, g: g, b: b, a: a, lum: lum, chroma: chroma };
      }

      function isFullscreenActive() {
        return Boolean(document.fullscreenElement || document.webkitFullscreenElement);
      }

      function detectNativeDark() {
        var root = document.documentElement;
        if (!root) return false;
        var wasDark = root.getAttribute("data-vs-dark-surface") === "1";
        if (wasDark) root.removeAttribute("data-vs-dark-surface");
        var bodyCol = document.body ? parseRGBA(getComputedStyle(document.body).backgroundColor) : null;
        var rootCol = parseRGBA(getComputedStyle(root).backgroundColor);
        var chosen = (bodyCol && bodyCol.a >= 0.25) ? bodyCol : ((rootCol && rootCol.a >= 0.25) ? rootCol : null);
        if (wasDark) root.setAttribute("data-vs-dark-surface", "1");
        if (!chosen) return false;
        return chosen.lum < 0.30;
      }

      function hasWhiteGradient(bgImage) {
        if (!bgImage || bgImage === "none") return false;
        if (bgImage.indexOf("gradient") === -1) return false;
        if (bgImage.indexOf("url(") !== -1) return false;
        var lower = bgImage.toLowerCase();
        return (
          lower.indexOf("255, 255, 255") !== -1 ||
          lower.indexOf("255,255,255") !== -1 ||
          lower.indexOf("#fff") !== -1
        );
      }

      function styleElement(el) {
        if (!el || el.nodeType !== 1) return;
        var tag = el.tagName;
        if (!tag || SKIP_TAGS[tag] || tag === "HTML" || tag === "BODY") return;

        var cs;
        try {
          cs = getComputedStyle(el);
        } catch (e) {
          return;
        }
        if (cs.display === "none") return;

        var bg = parseRGBA(cs.backgroundColor);
        var keepFg = false;

        if (bg && bg.a >= 0.25) {
          if (bg.a >= 0.5 && bg.lum >= 0.45 && bg.chroma >= 0.20) {
            keepFg = true;
            if (el.getAttribute("data-vs-keep-fg") !== "1") {
              el.setAttribute("data-vs-keep-fg", "1");
            }
          } else if ((bg.lum >= 0.68 && bg.chroma < 0.20) || (bg.lum >= 0.55 && bg.chroma < 0.10)) {
            var pos = cs.position;
            var targetBg;
            if (SURFACE_TAGS[tag] || pos === "fixed" || pos === "sticky") {
              targetBg = "surface";
            } else if (bg.lum < 0.94) {
              targetBg = "elevated";
            } else if (BASE_TAGS[tag]) {
              targetBg = "base";
            } else {
              targetBg = "surface";
            }
            if (el.getAttribute("data-vs-bg") !== targetBg) {
              el.setAttribute("data-vs-bg", targetBg);
            }
          }
        }

        if (hasWhiteGradient(cs.backgroundImage)) {
          if (el.getAttribute("data-vs-fade") !== "1") {
            el.setAttribute("data-vs-fade", "1");
          }
        }

        var parentKeepFg = el.parentElement && el.parentElement.getAttribute("data-vs-keep-fg") === "1";
        if (!keepFg && !parentKeepFg) {
          var fg = parseRGBA(cs.color);
          if (fg && fg.a >= 0.25 && fg.lum < 0.48) {
            var targetFg = fg.lum < 0.24 ? "light" : "muted";
            if (el.getAttribute("data-vs-fg") !== targetFg) {
              el.setAttribute("data-vs-fg", targetFg);
            }
          }
        }

        var bTop = parseRGBA(cs.borderTopColor);
        var bBot = parseRGBA(cs.borderBottomColor);
        if ((bTop && bTop.a >= 0.20 && bTop.lum >= 0.65 && bTop.chroma < 0.12) ||
            (bBot && bBot.a >= 0.20 && bBot.lum >= 0.65 && bBot.chroma < 0.12)) {
          if (el.getAttribute("data-vs-border") !== "1") {
            el.setAttribute("data-vs-border", "1");
          }
        }
      }

      function scanTree(root) {
        if (!root || isScanning) return;
        var docEl = document.documentElement;
        if (!docEl || docEl.getAttribute("data-vs-dark-surface") !== "1") return;
        isScanning = true;
        try {
          if (root.nodeType === 1) {
            styleElement(root);
          }
          var nodes = root.querySelectorAll ? root.querySelectorAll("*") : [];
          var limit = Math.min(nodes.length, 4000);
          for (var i = 0; i < limit; i++) {
            styleElement(nodes[i]);
          }
        } finally {
          isScanning = false;
        }
      }

      function scheduleScan(target) {
        if (scanTimer !== null) return;
        scanTimer = setTimeout(function() {
          scanTimer = null;
          if (document.documentElement && document.documentElement.getAttribute("data-vs-dark-surface") === "1") {
            scanTree(target || document.body || document.documentElement);
          }
        }, 80);
      }

      function ensureObserver() {
        if (observer || !document.documentElement) return;
        observer = new MutationObserver(function(mutations) {
          var docEl = document.documentElement;
          if (!docEl || docEl.getAttribute("data-vs-dark-surface") !== "1") return;
          var touched = false;
          for (var i = 0; i < mutations.length; i++) {
            var mut = mutations[i];
            if (mut.type === "childList" && mut.addedNodes && mut.addedNodes.length > 0) {
              touched = true;
              break;
            }
            if (mut.type === "attributes") {
              var attr = mut.attributeName;
              if (attr === "class" || attr === "style") {
                touched = true;
                break;
              }
            }
          }
          if (touched) {
            scheduleScan(document.body || document.documentElement);
          }
        });
        observer.observe(document.documentElement, {
          childList: true,
          subtree: true,
          attributes: true,
          attributeFilter: ["class", "style"]
        });
      }

      function applyCurrentTheme() {
        var root = document.documentElement;
        if (!root) return;
        ensureStyleTag();
        var mode = window[MODE_KEY] === "light" ? "light" : "dark";
        if (mode === "light" || isFullscreenActive()) {
          root.removeAttribute("data-vs-dark-surface");
          root.style.colorScheme = mode;
          return;
        }
        root.style.colorScheme = "dark";
        if (detectNativeDark()) {
          root.removeAttribute("data-vs-dark-surface");
          return;
        }
        root.setAttribute("data-vs-dark-surface", "1");
        ensureObserver();
        scanTree(document.body || root);
      }

      window.__vsSetTheme = function(mode) {
        window[MODE_KEY] = mode === "light" ? "light" : "dark";
        applyCurrentTheme();
      };

      if (document.readyState === "loading") {
        document.addEventListener("DOMContentLoaded", applyCurrentTheme, { once: true });
      } else {
        applyCurrentTheme();
      }
      window.addEventListener("load", function() {
        applyCurrentTheme();
        setTimeout(applyCurrentTheme, 300);
        setTimeout(applyCurrentTheme, 1000);
      });
      document.addEventListener("fullscreenchange", applyCurrentTheme);
      document.addEventListener("webkitfullscreenchange", applyCurrentTheme);
    })();
    """
  }
}

private enum WebMediaHandoffScript {
  static let handlerName = "vediosoulMediaHandoff"

  static func source(initiallyEnabled: Bool) -> String {
    let enabledLiteral = initiallyEnabled ? "true" : "false"
    return """
    (function() {
      if (window.__vsHandoffInstalled) return;
      window.__vsHandoffInstalled = true;

      window.__vsHandoffEnabled = \(enabledLiteral);
      window.__vsBypassedURLs = new Set();
      window.__vsLastPosted = { url: "", at: 0 };
      window.__vsLastHandedOffVideo = null;

      var MAX_CANDIDATES = 40;
      var CANDIDATE_WINDOW_MS = 120000;
      var BURST_WINDOW_MS = 10000;
      var TIMEUPDATE_INTERVAL_MS = 600;

      var lastGestureAt = 0;
      var lastPageHref = location.href;
      var lastReportedMainURL = "";
      var lastVideoAvailableKey = "";
      var mediaCandidates = [];
      var lastTimeUpdateCheck = new WeakMap();
      var scheduledAttempts = new WeakMap();
      var lastBlobAttemptAt = 0;

      var AD_URL_TOKENS = [
        "doubleclick", "googlesyndication", "2mdn", "imasdk",
        "adservice", "adsystem", "adserver", "adnxs",
        "rubiconproject", "pubmatic", "openx", "taboola",
        "outbrain", "teads", "spotx", "springserve",
        "fwmrm", "freewheel", "innovid", "flashtalking",
        "extremereach", "moatads", "serving-sys", "adsafeprotected",
        "brightroll", "tremorhub", "stickyadstv", "smartadserver",
        "criteo", "amazon-adsystem", "gampad", "pagead",
        "adclick", "ad_break", "adbreak", "preroll",
        "pre-roll", "midroll", "postroll", "vast",
        "vpaid", "sponsor", "commercial", "advert",
        "dclk_video_ads", "redirector.gvt1.com",
        "/ads/", "/ad/", "_ad_", "-ad-"
      ];

      var AD_FRAME_RE = /(^|[^a-z0-9])(ad|ads|advert|advertisement|adbreak|adslot|adunit|adplayer|adcontainer|adwrapper|preroll|midroll|postroll|ima|vast|vpaid|sponsor|commercial)([^a-z0-9]|$)/i;

      function getHandler() {
        return window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(handlerName);
      }

      function markGesture() {
        lastGestureAt = Date.now();
      }
      document.addEventListener("pointerdown", markGesture, true);
      document.addEventListener("click", markGesture, true);
      document.addEventListener("keydown", markGesture, true);

      function toAbsoluteHTTP(raw) {
        if (!raw || typeof raw !== "string") return null;
        var trimmed = raw.trim();
        if (!trimmed) return null;
        var lower = trimmed.toLowerCase();
        if (lower.indexOf("blob:") === 0 || lower.indexOf("data:") === 0 || lower.indexOf("mediastream:") === 0) {
          return null;
        }
        try {
          var parsed = new URL(trimmed, location.href);
          if (parsed.protocol === "http:" || parsed.protocol === "https:") {
            return parsed.href;
          }
        } catch (e) {}
        return null;
      }

      function isAdURL(url) {
        if (!url || typeof url !== "string") return false;
        var lower = url.toLowerCase();
        for (var i = 0; i < AD_URL_TOKENS.length; i++) {
          if (lower.indexOf(AD_URL_TOKENS[i]) !== -1) {
            return true;
          }
        }
        return false;
      }

      function isAdFrame() {
        if (window === window.top) return false;
        if (isAdURL(location.href)) return true;
        try {
          var frame = window.frameElement;
          if (frame) {
            var attrs = ["id", "className", "title", "src", "name"];
            for (var i = 0; i < attrs.length; i++) {
              var val = attrs[i] === "className" ? frame.className : frame.getAttribute(attrs[i]);
              if (typeof val === "string" && (isAdURL(val) || AD_FRAME_RE.test(val))) {
                return true;
              }
            }
          }
        } catch (e) {}
        return false;
      }

      function isIgnoredSegmentURL(url) {
        var lower = url.toLowerCase();
        if (/\\.(ts|m4s|m4a|aac|vtt|srt)(\\?|$)/i.test(lower)) return true;
        if (/\\/(init|seg|segment|chunk|frag)[-_.]|subtitle|caption|webvtt|audio[_-]?only|\\/audio\\//i.test(lower)) return true;
        if (/iframes?[-_]|[-_]a\\d+\\.m3u8(\\?|$)/i.test(lower)) return true;
        return false;
      }

      function isMasterHLSURL(url) {
        var lower = url.toLowerCase();
        var path = lower.split("?")[0];
        if (/chunklist|media[_-]|segment|[-_]v\\d+|[-_]a\\d+|iframes?/i.test(path)) return false;
        return /master|index|manifest|playlist/i.test(path);
      }

      function recordMediaCandidate(rawURL, contentType) {
        var href = toAbsoluteHTTP(rawURL);
        if (!href) return;
        if (isAdURL(href) || isIgnoredSegmentURL(href)) return;

        var ct = typeof contentType === "string" ? contentType.toLowerCase() : "";
        var isHLS = /\\.m3u8(\\?|$)/i.test(href) || ct.indexOf("mpegurl") !== -1;
        var isDirect = /\\.(mp4|m4v|webm|mov)(\\?|$)/i.test(href) ||
                       ct.indexOf("video/mp4") !== -1 ||
                       ct.indexOf("video/webm") !== -1 ||
                       ct.indexOf("video/quicktime") !== -1;
        if (!isHLS && !isDirect) return;

        var isMaster = isHLS && isMasterHLSURL(href);
        var now = Date.now();
        var isNew = true;

        for (var i = 0; i < mediaCandidates.length; i++) {
          if (mediaCandidates[i].url === href) {
            mediaCandidates[i].at = now;
            mediaCandidates[i].isHLS = mediaCandidates[i].isHLS || isHLS;
            mediaCandidates[i].isMaster = mediaCandidates[i].isMaster || isMaster;
            isNew = false;
            break;
          }
        }
        if (isNew) {
          mediaCandidates.push({ url: href, isHLS: isHLS, isMaster: isMaster, at: now });
          while (mediaCandidates.length > MAX_CANDIDATES) {
            mediaCandidates.shift();
          }
          var handler = getHandler();
          if (handler) {
            handler.postMessage({
              action: "mediaCandidate",
              url: href,
              isHLS: isHLS,
              isMaster: isMaster
            });
          }
        }

        // If a blob video is actively playing while a fresh stream manifest arrives, hand off immediately.
        var videos = document.querySelectorAll("video");
        for (var v = 0; v < videos.length; v++) {
          var vid = videos[v];
          if (vid && !vid.paused && !vid.__vsBypassed) {
            var cur = (vid.currentSrc || vid.src || "").toLowerCase();
            if (cur.indexOf("blob:") === 0) {
              attemptHandoff(vid);
            }
          }
        }
      }

      function handlePossiblePageChange() {
        var current = location.href;
        if (current === lastPageHref) return;
        lastPageHref = current;
        lastReportedMainURL = "";
        lastVideoAvailableKey = "";
        mediaCandidates = [];
        lastBlobAttemptAt = 0;
        var handler = getHandler();
        if (handler && window === window.top) {
          handler.postMessage({ action: "pageChanged", href: current });
          setTimeout(reportPageMainVideo, 400);
          setTimeout(reportPageMainVideo, 1200);
        }
      }

      try {
        var origPush = history.pushState;
        if (origPush) {
          history.pushState = function() {
            var res = origPush.apply(this, arguments);
            handlePossiblePageChange();
            return res;
          };
        }
        var origReplace = history.replaceState;
        if (origReplace) {
          history.replaceState = function() {
            var res = origReplace.apply(this, arguments);
            handlePossiblePageChange();
            return res;
          };
        }
        window.addEventListener("popstate", handlePossiblePageChange);
        window.addEventListener("hashchange", handlePossiblePageChange);
      } catch (e) {}

      try {
        if (typeof window.fetch === "function") {
          var origFetch = window.fetch;
          window.fetch = function(input, init) {
            var reqURL = "";
            try {
              reqURL = typeof input === "string" ? input : (input && input.url ? input.url : "");
            } catch (e) {}
            var promise = origFetch.apply(this, arguments);
            if (promise && typeof promise.then === "function") {
              promise.then(function(resp) {
                try {
                  var finalURL = (resp && resp.url) ? resp.url : reqURL;
                  var ct = (resp && resp.headers && resp.headers.get) ? resp.headers.get("content-type") : "";
                  recordMediaCandidate(finalURL, ct);
                } catch (e) {}
              }, function() {});
            }
            return promise;
          };
        }
      } catch (e) {}

      try {
        if (window.XMLHttpRequest && window.XMLHttpRequest.prototype) {
          var origOpen = window.XMLHttpRequest.prototype.open;
          var origSend = window.XMLHttpRequest.prototype.send;
          window.XMLHttpRequest.prototype.open = function(method, url) {
            try {
              this.__vsReqURL = typeof url === "string" ? url : (url && url.toString ? url.toString() : "");
            } catch (e) {}
            return origOpen.apply(this, arguments);
          };
          window.XMLHttpRequest.prototype.send = function() {
            var xhr = this;
            try {
              xhr.addEventListener("load", function() {
                try {
                  var finalURL = xhr.responseURL || xhr.__vsReqURL || "";
                  var ct = xhr.getResponseHeader ? xhr.getResponseHeader("content-type") : "";
                  recordMediaCandidate(finalURL, ct);
                } catch (e) {}
              });
            } catch (e) {}
            return origSend.apply(this, arguments);
          };
        }
      } catch (e) {}

      try {
        if (typeof PerformanceObserver === "function") {
          var perfObs = new PerformanceObserver(function(list) {
            var entries = list.getEntries ? list.getEntries() : [];
            for (var i = 0; i < entries.length; i++) {
              var entry = entries[i];
              if (entry && typeof entry.name === "string") {
                recordMediaCandidate(entry.name, "");
              }
            }
          });
          perfObs.observe({ type: "resource", buffered: true });
        }
      } catch (e) {}

      function pickBestCandidate(excludingURL) {
        var now = Date.now();
        var fresh = [];
        for (var i = 0; i < mediaCandidates.length; i++) {
          var c = mediaCandidates[i];
          if (now - c.at <= CANDIDATE_WINDOW_MS &&
              !isAdURL(c.url) &&
              !window.__vsBypassedURLs.has(c.url) &&
              (!excludingURL || c.url !== excludingURL)) {
            fresh.push(c);
          }
        }
        if (fresh.length === 0) return null;

        var hls = fresh.filter(function(c) { return c.isHLS; });
        if (hls.length > 0) {
          var masters = hls.filter(function(c) { return c.isMaster; });
          if (masters.length > 0) return masters[masters.length - 1].url;
          var newestAt = hls[hls.length - 1].at;
          var burst = hls.filter(function(c) { return newestAt - c.at <= BURST_WINDOW_MS; });
          return burst[0].url;
        }
        return fresh[fresh.length - 1].url;
      }

      function findContentURLInJSON(node) {
        if (!node || typeof node !== "object") return null;
        if (Array.isArray(node)) {
          for (var i = 0; i < node.length; i++) {
            var foundArr = findContentURLInJSON(node[i]);
            if (foundArr) return foundArr;
          }
          return null;
        }
        if (typeof node.contentUrl === "string") {
          var href = toAbsoluteHTTP(node.contentUrl);
          if (href && !isAdURL(href) && /\\.(m3u8|mp4|m4v|webm|mov)(\\?|$)/i.test(href)) {
            return href;
          }
        }
        var keys = Object.keys(node);
        for (var k = 0; k < keys.length; k++) {
          var val = node[keys[k]];
          if (val && typeof val === "object") {
            var nested = findContentURLInJSON(val);
            if (nested) return nested;
          }
        }
        return null;
      }

      function extractJSONLDMediaURL(excludingURL) {
        var scripts = document.querySelectorAll('script[type="application/ld+json"]');
        for (var i = 0; i < scripts.length; i++) {
          try {
            var parsed = JSON.parse(scripts[i].textContent || "");
            var found = findContentURLInJSON(parsed);
            if (found &&
                !window.__vsBypassedURLs.has(found) &&
                (!excludingURL || found !== excludingURL)) {
              return found;
            }
          } catch (e) {}
        }
        return null;
      }

      function extractOGVideoURL(excludingURL) {
        var props = ['meta[property="og:video:secure_url"]', 'meta[property="og:video:url"]', 'meta[property="og:video"]'];
        for (var i = 0; i < props.length; i++) {
          var tags = document.querySelectorAll(props[i]);
          for (var j = 0; j < tags.length; j++) {
            var raw = tags[j].getAttribute("content");
            var href = toAbsoluteHTTP(raw);
            if (href &&
                !isAdURL(href) &&
                !window.__vsBypassedURLs.has(href) &&
                (!excludingURL || href !== excludingURL) &&
                /\\.(m3u8|mp4|m4v|webm|mov)(\\?|$)/i.test(href)) {
              return href;
            }
          }
        }
        return null;
      }

      function scanAppJSONMediaURLs(excludingURL) {
        var scripts = document.querySelectorAll('script[type="application/json"]');
        var hls = [];
        var direct = [];
        var seen = new Set();
        var urlRe = /https?:\\/\\/[^"'\\s<>\\\\]+?\\.(?:m3u8|mp4|m4v|webm|mov)(?:\\?[^"'\\s<>\\\\]*)?/ig;

        for (var i = 0; i < scripts.length; i++) {
          var txt = scripts[i].textContent || "";
          if (txt.length < 20 || txt.length > 500000) continue;
          var normalized = txt.replace(/\\\\\\//g, "/").replace(/\\u002F/ig, "/").replace(/\\u0026/ig, "&");
          urlRe.lastIndex = 0;
          var m;
          while ((m = urlRe.exec(normalized)) !== null) {
            var candidate = toAbsoluteHTTP(m[0]);
            if (!candidate || seen.has(candidate)) continue;
            seen.add(candidate);
            if (isAdURL(candidate) || isIgnoredSegmentURL(candidate)) continue;
            if (window.__vsBypassedURLs.has(candidate)) continue;
            if (excludingURL && candidate === excludingURL) continue;
            if (/thumb|preview|poster|sprite|storyboard|teaser|bumper/i.test(candidate)) continue;
            if (/\\.m3u8(\\?|$)/i.test(candidate)) hls.push(candidate);
            else direct.push(candidate);
          }
        }
        return { hls: hls, direct: direct };
      }

      function pickBestDirectURL(urls) {
        var best = urls[0];
        var bestScore = -1;
        for (var i = 0; i < urls.length; i++) {
          var u = urls[i];
          var score = /1080|fhd/i.test(u) ? 1080 : (/720|hd/i.test(u) ? 720 : (/480|sd/i.test(u) ? 480 : 0));
          if (score > bestScore) { bestScore = score; best = u; }
        }
        return best;
      }

      function extractUnambiguousAppJSONMediaURL(excludingURL) {
        var found = scanAppJSONMediaURLs(excludingURL);
        if (found.hls.length >= 1 && found.hls.length <= 3) {
          for (var h = 0; h < found.hls.length; h++) {
            if (isMasterHLSURL(found.hls[h])) return found.hls[h];
          }
          return found.hls[0];
        }
        if (found.direct.length >= 1 && found.direct.length <= 4) {
          return found.direct.length <= 2 ? found.direct[0] : pickBestDirectURL(found.direct);
        }
        return null;
      }

      function extractDirectMediaURL(video) {
        var direct = toAbsoluteHTTP(video.currentSrc) || toAbsoluteHTTP(video.src);
        if (direct) return direct;

        var sources = video.querySelectorAll("source[src]");
        for (var i = 0; i < sources.length; i++) {
          var srcURL = toAbsoluteHTTP(sources[i].getAttribute("src"));
          if (srcURL) return srcURL;
        }
        return null;
      }

      function extractPageMainVideoURL(excludingURL) {
        var videos = document.querySelectorAll("video");
        for (var i = 0; i < videos.length; i++) {
          var vURL = extractDirectMediaURL(videos[i]);
          if (vURL &&
              !isAdURL(vURL) &&
              !window.__vsBypassedURLs.has(vURL) &&
              (!excludingURL || vURL !== excludingURL)) {
            return vURL;
          }
        }
        return pickBestCandidate(excludingURL)
            || extractJSONLDMediaURL(excludingURL)
            || extractOGVideoURL(excludingURL)
            || extractUnambiguousAppJSONMediaURL(excludingURL);
      }

      function reportPageMainVideo() {
        if (window !== window.top) return;
        var handler = getHandler();
        if (!handler) return;
        var mainURL = extractPageMainVideoURL(null);
        if (mainURL && mainURL !== lastReportedMainURL) {
          lastReportedMainURL = mainURL;
          handler.postMessage({ action: "pageMainVideo", url: mainURL });
        }
      }

      function extractSubtitles(video) {
        var tracks = video.querySelectorAll("track");
        var ranked = [];
        for (var i = 0; i < tracks.length; i++) {
          var t = tracks[i];
          var kind = (t.getAttribute("kind") || "").toLowerCase();
          if (kind !== "" && kind !== "subtitles" && kind !== "captions") continue;
          var href = toAbsoluteHTTP(t.getAttribute("src"));
          if (!href) continue;
          var lang = (t.getAttribute("srclang") || "").toLowerCase();
          var score = 0;
          if (t.track && t.track.mode === "showing") score += 100;
          if (t.hasAttribute("default")) score += 50;
          if (lang.indexOf("zh") === 0) score += 30;
          else if (lang.indexOf("en") === 0) score += 20;
          ranked.push({ url: href, score: score });
        }
        ranked.sort(function(a, b) { return b.score - a.score; });
        var result = [];
        var seen = new Set();
        for (var j = 0; j < ranked.length && result.length < 2; j++) {
          if (!seen.has(ranked[j].url)) {
            seen.add(ranked[j].url);
            result.push(ranked[j].url);
          }
        }
        return result;
      }

      function isEligibleVideo(video, forced) {
        if (!video || video.tagName !== "VIDEO") return false;
        if (!forced && video.__vsBypassed) return false;
        if (video.mediaKeys) return false;
        if (video.loop && video.muted && !video.controls) return false;
        if (video.duration > 0 && video.duration < 5 && video.loop && video.muted) return false;

        if (!forced) {
          var rect;
          try {
            rect = video.getBoundingClientRect();
          } catch (e) {
            rect = { width: 0, height: 0 };
          }
          var wasUserGestureRecent = (Date.now() - lastGestureAt) <= 5000;
          if (video.muted && !video.controls && rect.width > 0 && rect.width < 220 && !wasUserGestureRecent) {
            return false;
          }
        }
        return true;
      }

      function notifyVideoAvailable(video) {
        if (!isEligibleVideo(video, false)) return;
        var handler = getHandler();
        if (!handler) return;
        var url = extractDirectMediaURL(video) || "";
        var key = location.href + "|" + url;
        if (key === lastVideoAvailableKey) return;
        lastVideoAvailableKey = key;
        handler.postMessage({ action: "videoAvailable", url: url });
      }

      function getTopTitle() {
        try {
          if (window.top && window.top.document && window.top.document.title) {
            return window.top.document.title;
          }
        } catch (e) {}
        return document.title || "";
      }

      function getTopHref() {
        try {
          if (window.top && window.top.location && window.top.location.href) {
            return window.top.location.href;
          }
        } catch (e) {}
        return location.href;
      }

      function getPosterURL(video) {
        if (video && video.poster) {
          var p = toAbsoluteHTTP(video.poster);
          if (p) return p;
        }
        try {
          var doc = (window.top && window.top.document) ? window.top.document : document;
          var meta = doc.querySelector('meta[property="og:image"], meta[name="twitter:image"]');
          if (meta) {
            var og = toAbsoluteHTTP(meta.getAttribute("content"));
            if (og) return og;
          }
        } catch (e) {}
        return "";
      }

      function scheduleAttempt(video, delayMs) {
        if (!video || scheduledAttempts.has(video)) return;
        var timer = setTimeout(function() {
          scheduledAttempts.delete(video);
          if (!video.paused) {
            attemptHandoff(video);
          }
        }, delayMs);
        scheduledAttempts.set(video, timer);
      }

      function postHandoff(handler, video, url, companionURL, isLikelyAd, forced) {
        if (!forced && window.__vsBypassedURLs.has(url)) return;
        var now = Date.now();
        if (!forced && window.__vsLastPosted.url === url && (now - window.__vsLastPosted.at) < 2500) {
          return;
        }
        window.__vsLastPosted = { url: url, at: now };
        if (video) {
          window.__vsLastHandedOffVideo = video;
          try {
            video.pause();
          } catch (e) {}
        }
        handler.postMessage({
          action: "handoff",
          url: url,
          companionURL: companionURL,
          isLikelyAd: isLikelyAd,
          forced: Boolean(forced),
          title: getTopTitle(),
          referrer: getTopHref(),
          userAgent: navigator.userAgent,
          subtitles: video ? extractSubtitles(video) : [],
          posterURL: getPosterURL(video)
        });
      }

      function attemptHandoff(video, forced) {
        handlePossiblePageChange();
        if (!isEligibleVideo(video, forced)) return;
        notifyVideoAvailable(video);
        if (!forced && !window.__vsHandoffEnabled) return;
        var handler = getHandler();
        if (!handler) return;

        var rawCurrent = (video.currentSrc || video.src || "").toLowerCase();
        var mediaURL = extractDirectMediaURL(video);
        var isBlob = rawCurrent.indexOf("blob:") === 0;

        if (mediaURL) {
          var isLikelyAd = isAdURL(mediaURL) || isAdFrame() || (video.duration > 0 && video.duration <= 65);
          var companionURL = isLikelyAd ? (extractPageMainVideoURL(mediaURL) || "") : "";
          postHandoff(handler, video, mediaURL, companionURL, isLikelyAd, forced);
          return;
        }

        if (isBlob && !video.mediaKeys) {
          var resolvedURL = pickBestCandidate(null) || extractPageMainVideoURL(null);
          if (resolvedURL) {
            postHandoff(handler, video, resolvedURL, "", false, forced);
            return;
          }

          var t = Date.now();
          if (!forced && (t - lastBlobAttemptAt < 800)) return;
          lastBlobAttemptAt = t;
          window.__vsLastHandedOffVideo = video;
          handler.postMessage({
            action: "handoffBlob",
            forced: Boolean(forced),
            title: getTopTitle(),
            referrer: getTopHref(),
            userAgent: navigator.userAgent,
            subtitles: extractSubtitles(video),
            posterURL: getPosterURL(video)
          });
        }
      }

      function broadcastToFrames(message) {
        var frames = document.querySelectorAll("iframe");
        for (var i = 0; i < frames.length; i++) {
          try {
            if (frames[i].contentWindow) {
              frames[i].contentWindow.postMessage(message, "*");
            }
          } catch (e) {}
        }
      }

      window.__vsSetHandoffEnabled = function(enabled) {
        window.__vsHandoffEnabled = Boolean(enabled);
        broadcastToFrames({ type: "__vsSetHandoffEnabled", enabled: Boolean(enabled) });
      };

      window.__vsFallbackToWebPlayer = function(url) {
        if (typeof url === "string" && url) {
          window.__vsBypassedURLs.add(url);
        }
        var video = window.__vsLastHandedOffVideo;
        if (video) {
          video.__vsBypassed = true;
          try {
            var p = video.play();
            if (p && typeof p.catch === "function") p.catch(function() {});
          } catch (e) {}
        }
        broadcastToFrames({ type: "__vsFallbackToWebPlayer", url: url });
      };

      window.__vsTriggerManualHandoff = function() {
        var videos = document.querySelectorAll("video");
        var bestVideo = null;
        var bestScore = -1;
        for (var i = 0; i < videos.length; i++) {
          var v = videos[i];
          if (!isEligibleVideo(v, true)) continue;
          var rect;
          try {
            rect = v.getBoundingClientRect();
          } catch (e) {
            rect = { width: 0, height: 0 };
          }
          var area = Math.max(0, rect.width) * Math.max(0, rect.height);
          var score = (!v.paused ? 1e9 : 0) + area;
          if (score > bestScore) {
            bestScore = score;
            bestVideo = v;
          }
        }
        if (bestVideo) {
          attemptHandoff(bestVideo, true);
        } else if (window === window.top) {
          var handler = getHandler();
          var mainURL = extractPageMainVideoURL(null);
          if (handler && mainURL) {
            postHandoff(handler, null, mainURL, "", false, true);
          }
        }
        broadcastToFrames({ type: "__vsTriggerManualHandoff" });
      };

      window.addEventListener("message", function(event) {
        var data = event && event.data;
        if (!data || typeof data !== "object") return;
        if (data.type === "__vsSetHandoffEnabled") {
          window.__vsSetHandoffEnabled(data.enabled);
        } else if (data.type === "__vsFallbackToWebPlayer" && typeof data.url === "string") {
          window.__vsFallbackToWebPlayer(data.url);
        } else if (data.type === "__vsTriggerManualHandoff") {
          window.__vsTriggerManualHandoff();
        }
      });

      var mediaEvents = ["play", "playing", "loadedmetadata", "loadeddata", "canplay", "durationchange"];
      for (var i = 0; i < mediaEvents.length; i++) {
        document.addEventListener(mediaEvents[i], function(ev) {
          var target = ev && ev.target;
          if (!target || target.tagName !== "VIDEO" || target.paused) return;
          if (ev.type === "play" && !target.currentSrc && !target.src) {
            scheduleAttempt(target, 150);
          } else {
            attemptHandoff(target);
          }
        }, true);
      }

      document.addEventListener("timeupdate", function(ev) {
        var target = ev && ev.target;
        if (!target || target.tagName !== "VIDEO" || target.paused) return;
        if (target.currentTime <= 0.1 || target.readyState < 1) return;
        var now = Date.now();
        var prev = lastTimeUpdateCheck.get(target) || 0;
        if (now - prev < TIMEUPDATE_INTERVAL_MS) return;
        lastTimeUpdateCheck.set(target, now);
        attemptHandoff(target);
      }, true);

      if (window.HTMLMediaElement && window.HTMLMediaElement.prototype && window.HTMLMediaElement.prototype.play) {
        var origPlay = window.HTMLMediaElement.prototype.play;
        window.HTMLMediaElement.prototype.play = function() {
          var self = this;
          var promise = origPlay.apply(self, arguments);
          if (self && self.tagName === "VIDEO") {
            if (self.currentSrc || self.src) {
              attemptHandoff(self);
            } else {
              scheduleAttempt(self, 150);
            }
          }
          return promise;
        };
      }

      if (document.readyState === "loading") {
        document.addEventListener("DOMContentLoaded", reportPageMainVideo, { once: true });
      } else {
        reportPageMainVideo();
      }
      window.addEventListener("load", function() {
        reportPageMainVideo();
        setTimeout(reportPageMainVideo, 400);
        setTimeout(reportPageMainVideo, 1200);
      });
    })();
    """
  }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
  weak var delegate: WKScriptMessageHandler?

  init(delegate: WKScriptMessageHandler) {
    self.delegate = delegate
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    delegate?.userContentController(userContentController, didReceive: message)
  }
}

@MainActor
@Observable
final class PluginWebController: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
  var canGoBack: Bool = false
  var canGoForward: Bool = false
  var isLoading: Bool = false
  var isInitialLoading: Bool = true
  var estimatedProgress: Double = 0
  var currentURL: URL? = nil
  var pageTitle: String = ""
  var pageSiteLogoURL: String? = nil
  var hasDetectableVideo: Bool = false
  var loadError: String? = nil

  private struct WebMediaCandidate {
    let url: URL
    let isHLS: Bool
    let isMaster: Bool
    var recordedAt: Date
  }

  weak var webView: WKWebView?
  var handoffEnabled: Bool = true
  var isWebViewHidden: Bool = false
  var allowedHosts: [String] = []
  var onMediaHandoff: ((WebMediaHandoffPayload) -> Void)?
  var onCompanionMediaDiscovered: ((URL) -> Void)?
  var onExternalLinkOpened: ((URL) -> Void)?

  private var homeURL: URL?
  private var observations: [NSKeyValueObservation] = []
  private var hasCommittedNavigation: Bool = false
  private var revealTask: Task<Void, Never>? = nil
  private var manualHandoffFallbackTask: Task<Void, Never>? = nil
  private var currentAppearance: AppAppearanceMode = .dark
  private var mediaCandidates: [WebMediaCandidate] = []
  private var pageMainVideoURL: URL? = nil
  private var bypassedURLs: Set<String> = []
  private var lastHandoffURL: String = ""
  private var lastHandoffTime: Date = .distantPast
  private var suppressHandoffUntil: Date = .distantPast
  private var suppressedDepartingHref: String? = nil

  func attach(
    _ webView: WKWebView,
    initialURL: URL,
    appearanceMode: AppAppearanceMode,
    handoffEnabled: Bool,
    allowedHosts: [String]
  ) {
    detach()
    self.webView = webView
    self.homeURL = initialURL
    self.currentURL = initialURL
    self.currentAppearance = appearanceMode
    self.handoffEnabled = handoffEnabled
    self.allowedHosts = allowedHosts
    self.isInitialLoading = true
    self.hasCommittedNavigation = false
    self.hasDetectableVideo = false
    self.loadError = nil
    webView.navigationDelegate = self
    webView.uiDelegate = self

    observations = [
      webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in self?.canGoBack = view.canGoBack }
      },
      webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in self?.canGoForward = view.canGoForward }
      },
      webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in self?.isLoading = view.isLoading }
      },
      webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in
          guard let self else { return }
          self.estimatedProgress = view.estimatedProgress
          if self.isInitialLoading && self.hasCommittedNavigation && view.estimatedProgress >= 0.72 {
            self.finishInitialLoading()
          }
        }
      },
      webView.observe(\.url, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in
          if let url = view.url,
             let scheme = url.scheme?.lowercased(),
             scheme == "http" || scheme == "https" {
            self?.currentURL = url
          }
        }
      },
      webView.observe(\.title, options: [.initial, .new]) { [weak self] view, _ in
        Task { @MainActor in
          self?.pageTitle = view.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
      },
    ]

    load(initialURL)
  }

  private func resetPageMediaState() {
    manualHandoffFallbackTask?.cancel()
    manualHandoffFallbackTask = nil
    mediaCandidates.removeAll()
    pageMainVideoURL = nil
    hasDetectableVideo = false
  }

  func detach() {
    revealTask?.cancel()
    revealTask = nil
    resetPageMediaState()
    observations.forEach { $0.invalidate() }
    observations.removeAll()
    mediaCandidates.removeAll()
    pageMainVideoURL = nil
    bypassedURLs.removeAll()
    lastHandoffURL = ""
    suppressedDepartingHref = nil
    suppressHandoffUntil = .distantPast
    if let webView {
      webView.configuration.userContentController.removeScriptMessageHandler(forName: WebMediaHandoffScript.handlerName)
      webView.stopLoading()
      webView.pauseAllMediaPlayback(completionHandler: nil)
      webView.closeAllMediaPresentations(completionHandler: nil)
      webView.navigationDelegate = nil
      webView.uiDelegate = nil
      webView.loadHTMLString("", baseURL: nil)
    }
    webView = nil
  }

  func setHomeURL(_ url: URL) {
    homeURL = url
  }

  func pauseAllMedia() {
    webView?.pauseAllMediaPlayback(completionHandler: nil)
  }

  @discardableResult
  func returnToListPage() -> Bool {
    pauseAllMedia()
    resetPageMediaState()
    lastHandoffURL = ""
    suppressedDepartingHref = currentURL?.absoluteString
    suppressHandoffUntil = Date().addingTimeInterval(0.8)

    if canGoBack {
      goBack()
      return true
    }
    if let homeURL, currentURL != homeURL {
      goHome()
      return true
    }
    return false
  }

  func setHandoffEnabled(_ enabled: Bool) {
    handoffEnabled = enabled
    let literal = enabled ? "true" : "false"
    webView?.evaluateJavaScript(
      "window.__vsSetHandoffEnabled && window.__vsSetHandoffEnabled(\(literal));",
      completionHandler: nil
    )
  }

  func fallbackToWebPlayer(url: String) {
    bypassedURLs.insert(url)
    guard let jsonData = try? JSONEncoder().encode(url),
          let jsonString = String(data: jsonData, encoding: .utf8) else {
      return
    }
    webView?.evaluateJavaScript(
      "window.__vsFallbackToWebPlayer && window.__vsFallbackToWebPlayer(\(jsonString));",
      completionHandler: nil
    )
  }

  func triggerManualHandoff() {
    suppressHandoffUntil = .distantPast
    suppressedDepartingHref = nil
    lastHandoffURL = ""
    manualHandoffFallbackTask?.cancel()
    webView?.evaluateJavaScript(
      "window.__vsTriggerManualHandoff && window.__vsTriggerManualHandoff();",
      completionHandler: nil
    )
    manualHandoffFallbackTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 250_000_000)
      guard !Task.isCancelled,
            let self,
            !self.isWebViewHidden,
            let fallbackURL = self.pickBestCandidate(excluding: nil) ?? self.pageMainVideoURL else {
        return
      }
      self.dispatchHandoff(
        urls: [fallbackURL],
        body: [
          "title": self.pageTitle,
          "referrer": self.currentURL?.absoluteString ?? "",
        ],
        isLikelyAd: false,
        ignoreDedup: true
      )
    }
  }

  func load(_ url: URL, showInitialVeil: Bool = false) {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
    revealTask?.cancel()
    revealTask = nil
    resetPageMediaState()
    currentURL = url
    loadError = nil
    hasCommittedNavigation = false
    if showInitialVeil {
      isInitialLoading = true
    }
    webView?.load(URLRequest(url: url))
  }

  func goHome() {
    guard let target = homeURL else { return }
    if currentURL == target {
      reload()
    } else {
      load(target, showInitialVeil: true)
    }
  }

  func retry() {
    guard let target = currentURL ?? homeURL else { return }
    load(target, showInitialVeil: true)
  }

  func goBack() {
    guard canGoBack else { return }
    webView?.goBack()
  }

  func goForward() {
    guard canGoForward else { return }
    webView?.goForward()
  }

  func reload() {
    guard let webView else { return }
    loadError = nil
    webView.reload()
  }

  func applyTheme(_ mode: AppAppearanceMode) {
    currentAppearance = mode
    guard let webView else { return }
    webView.appearance = NSAppearance(named: mode.nsAppearanceName)
    let jsMode = mode == .light ? "light" : "dark"
    webView.evaluateJavaScript("window.__vsSetTheme && window.__vsSetTheme('\(jsMode)');", completionHandler: nil)
  }

  private func finishInitialLoading() {
    revealTask?.cancel()
    revealTask = nil
    if isInitialLoading {
      isInitialLoading = false
    }
  }

  private func scheduleSafetyReveal() {
    revealTask?.cancel()
    revealTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 4_500_000_000)
      guard !Task.isCancelled else { return }
      self?.finishInitialLoading()
    }
  }

  private func recordCandidate(url: URL, isHLS: Bool, isMaster: Bool) {
    let now = Date()
    if let idx = mediaCandidates.firstIndex(where: { $0.url == url }) {
      mediaCandidates[idx].recordedAt = now
      if isHLS { mediaCandidates[idx] = WebMediaCandidate(url: url, isHLS: true, isMaster: mediaCandidates[idx].isMaster || isMaster, recordedAt: now) }
      return
    }
    mediaCandidates.append(WebMediaCandidate(url: url, isHLS: isHLS, isMaster: isMaster, recordedAt: now))
    while mediaCandidates.count > 40 {
      mediaCandidates.removeFirst()
    }
  }

  private func pickBestCandidate(excluding excludingURL: String? = nil) -> URL? {
    let now = Date()
    let fresh = mediaCandidates.filter {
      now.timeIntervalSince($0.recordedAt) <= 120
        && !bypassedURLs.contains($0.url.absoluteString)
        && (excludingURL == nil || $0.url.absoluteString != excludingURL)
    }
    guard !fresh.isEmpty else { return nil }
    let hls = fresh.filter { $0.isHLS }
    if !hls.isEmpty {
      if let newestMaster = hls.last(where: { $0.isMaster }) {
        return newestMaster.url
      }
      if let newestAt = hls.last?.recordedAt {
        let burst = hls.filter { newestAt.timeIntervalSince($0.recordedAt) <= 10 }
        return burst.first?.url
      }
    }
    return fresh.last?.url
  }

  private func parseSubtitleURLs(from body: [String: Any]) -> [URL] {
    let rawSubtitles = body["subtitles"] as? [String] ?? []
    return rawSubtitles.compactMap { str -> URL? in
      guard let url = URL(string: str),
            let s = url.scheme?.lowercased(),
            s == "http" || s == "https" else {
        return nil
      }
      return url
    }
  }

  private func dispatchHandoff(
    urls: [URL],
    body: [String: Any],
    isLikelyAd: Bool,
    ignoreDedup: Bool = false
  ) {
    let now = Date()
    let rawReferrer = (body["referrer"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ignoreDedup {
      if now < suppressHandoffUntil {
        return
      }
      if let suppressed = suppressedDepartingHref,
         let rawReferrer,
         rawReferrer == suppressed {
        return
      }
    }
    guard let firstURL = urls.first else { return }
    let abs = firstURL.absoluteString
    if !ignoreDedup {
      guard !bypassedURLs.contains(abs) else { return }
      if lastHandoffURL == abs && now.timeIntervalSince(lastHandoffTime) < 2.5 {
        return
      }
    }
    lastHandoffURL = abs
    lastHandoffTime = now

    let rawTitle = (body["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let rawUserAgent = (body["userAgent"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let rawPoster = (body["posterURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

    pauseAllMedia()
    let payload = WebMediaHandoffPayload(
      urls: urls,
      title: (rawTitle?.isEmpty == false) ? rawTitle : nil,
      referrer: (rawReferrer?.isEmpty == false) ? rawReferrer : nil,
      userAgent: (rawUserAgent?.isEmpty == false) ? rawUserAgent : nil,
      subtitleURLs: parseSubtitleURLs(from: body),
      isLikelyAd: isLikelyAd,
      posterURL: (rawPoster?.isEmpty == false) ? rawPoster : nil
    )
    onMediaHandoff?(payload)
  }

  private func validHTTPURL(from raw: String?) -> URL? {
    guard let raw,
          !raw.isEmpty,
          let url = URL(string: raw),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https" else {
      return nil
    }
    return url
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    guard message.name == WebMediaHandoffScript.handlerName,
          let body = message.body as? [String: Any] else {
      return
    }

    let action = (body["action"] as? String) ?? "handoff"
    switch action {
    case "pageChanged":
      if message.frameInfo.isMainFrame {
        resetPageMediaState()
        suppressedDepartingHref = nil
      }

    case "videoAvailable":
      hasDetectableVideo = true
      if let url = validHTTPURL(from: body["url"] as? String), pageMainVideoURL == nil {
        pageMainVideoURL = url
      }

    case "pageMainVideo":
      guard let url = validHTTPURL(from: body["url"] as? String) else { return }
      pageMainVideoURL = url
      hasDetectableVideo = true
      if isWebViewHidden {
        onCompanionMediaDiscovered?(url)
      }

    case "mediaCandidate":
      guard let candidateURL = validHTTPURL(from: body["url"] as? String) else { return }
      let isHLS = (body["isHLS"] as? Bool) ?? false
      let isMaster = (body["isMaster"] as? Bool) ?? false
      recordCandidate(url: candidateURL, isHLS: isHLS, isMaster: isMaster)
      hasDetectableVideo = true
      if isWebViewHidden {
        onCompanionMediaDiscovered?(candidateURL)
      }

    case "handoffBlob":
      let isForced = (body["forced"] as? Bool) ?? false
      guard (handoffEnabled || isForced), !isWebViewHidden,
            let candidateURL = pickBestCandidate(excluding: nil) ?? pageMainVideoURL else {
        return
      }
      manualHandoffFallbackTask?.cancel()
      manualHandoffFallbackTask = nil
      dispatchHandoff(urls: [candidateURL], body: body, isLikelyAd: false, ignoreDedup: isForced)

    default:
      let isForced = (body["forced"] as? Bool) ?? false
      guard (handoffEnabled || isForced), !isWebViewHidden,
            let mediaURL = validHTTPURL(from: body["url"] as? String) else {
        return
      }
      let isLikelyAd = (body["isLikelyAd"] as? Bool) ?? false
      var urls = [mediaURL]
      if isLikelyAd {
        let companion = validHTTPURL(from: body["companionURL"] as? String)
          ?? pickBestCandidate(excluding: mediaURL.absoluteString)
          ?? (pageMainVideoURL != mediaURL ? pageMainVideoURL : nil)
        if let companion, companion != mediaURL, (isForced || !bypassedURLs.contains(companion.absoluteString)) {
          urls.append(companion)
        }
      }
      manualHandoffFallbackTask?.cancel()
      manualHandoffFallbackTask = nil
      dispatchHandoff(urls: urls, body: body, isLikelyAd: isLikelyAd, ignoreDedup: isForced)
    }
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = navigationAction.request.url,
          let scheme = url.scheme?.lowercased() else {
      decisionHandler(.cancel)
      return
    }
    if scheme == "about" {
      decisionHandler(.allow)
      return
    }
    guard scheme == "http" || scheme == "https" else {
      decisionHandler(.cancel)
      return
    }
    let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
    guard isMainFrame else {
      decisionHandler(.allow)
      return
    }
    if allowedHosts.isEmpty || WebHostPolicy.isAllowed(url, patterns: allowedHosts) {
      decisionHandler(.allow)
      return
    }
    decisionHandler(.cancel)
    if navigationAction.navigationType == .linkActivated
      || navigationAction.navigationType == .formSubmitted
      || navigationAction.targetFrame == nil {
      NSWorkspace.shared.open(url)
      onExternalLinkOpened?(url)
    }
  }

  func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    hasCommittedNavigation = true
    loadError = nil
    resetPageMediaState()
    pageSiteLogoURL = nil
    suppressedDepartingHref = nil
    applyTheme(currentAppearance)
    setHandoffEnabled(handoffEnabled)
    if isInitialLoading {
      scheduleSafetyReveal()
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    applyTheme(currentAppearance)
    setHandoffEnabled(handoffEnabled)
    finishInitialLoading()
    extractPageSiteLogo(allowFallbackProbe: true)
    let finishedURL = webView.url?.absoluteString
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
      guard let self,
            self.pageSiteLogoURL == nil,
            self.webView?.url?.absoluteString == finishedURL else {
        return
      }
      self.extractPageSiteLogo(allowFallbackProbe: false)
    }
  }

  private func extractPageSiteLogo(allowFallbackProbe: Bool) {
    let js = """
    (function() {
      function isUnsupportedLogo(u) {
        return /\\.(?:svg|gif)(?:[?#]|$)/i.test(u || "");
      }
      function maxSize(el) {
        var s = (el.getAttribute("sizes") || "").trim().toLowerCase();
        if (!s || s === "any") return 0;
        var parts = s.split(/\\s+/);
        var best = 0;
        for (var i = 0; i < parts.length; i++) {
          var m = parts[i].match(/^(\\d+)x(\\d+)$/);
          if (m) {
            var dim = Math.max(parseInt(m[1], 10) || 0, parseInt(m[2], 10) || 0);
            if (dim > best) best = dim;
          }
        }
        return best;
      }
      function bestFrom(selector) {
        var list = document.querySelectorAll(selector);
        var bestURL = "";
        var bestScore = -1;
        for (var i = 0; i < list.length; i++) {
          var href = list[i].href || "";
          if (!href || !/^https?:\\/\\//i.test(href)) continue;
          if (isUnsupportedLogo(href)) continue;
          var score = maxSize(list[i]);
          if (score > bestScore) {
            bestScore = score;
            bestURL = href;
          }
        }
        return bestURL;
      }
      var apple = bestFrom('link[rel*="apple-touch-icon"]');
      if (apple) return apple;
      var icon = bestFrom('link[rel="icon"], link[rel="shortcut icon"]');
      if (icon) return icon;
      var imgs = document.querySelectorAll('header img, nav img, [class*="logo" i] img, img[class*="logo" i], img[alt*="logo" i], img[src*="logo" i]');
      var bestImgURL = "";
      var bestImgScore = -1;
      for (var j = 0; j < imgs.length; j++) {
        var img = imgs[j];
        if (!img.complete) continue;
        var w = img.naturalWidth || 0;
        var h = img.naturalHeight || 0;
        if (w < 24 || h < 24) continue;
        var ratio = Math.max(w, h) / Math.min(w, h);
        if (ratio > 3.5) continue;
        var src = img.currentSrc || img.src || "";
        if (!src || !/^https?:\\/\\//i.test(src) || isUnsupportedLogo(src)) continue;
        var score = (w * h) / (ratio >= 1.8 ? ratio : 1);
        if (score > bestImgScore) {
          bestImgScore = score;
          bestImgURL = src;
        }
      }
      return bestImgURL;
    })();
    """
    let targetOrigin: String? = {
      guard let url = webView?.url ?? currentURL,
            let scheme = url.scheme,
            let host = url.host else { return nil }
      if let port = url.port {
        return "\(scheme)://\(host):\(port)"
      }
      return "\(scheme)://\(host)"
    }()
    webView?.evaluateJavaScript(js) { [weak self] result, _ in
      let raw = (result as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if !raw.isEmpty,
         let url = URL(string: raw),
         let scheme = url.scheme?.lowercased(),
         scheme == "http" || scheme == "https" {
        Task { @MainActor in
          self?.pageSiteLogoURL = url.absoluteString
        }
        return
      }
      guard allowFallbackProbe, let origin = targetOrigin else { return }
      Task { @MainActor [weak self] in
        guard let self, self.pageSiteLogoURL == nil else { return }
        if let verified = await Self.probeImageLogoURL(origin: origin) {
          if self.pageSiteLogoURL == nil {
            self.pageSiteLogoURL = verified.absoluteString
          }
        }
      }
    }
  }

  private static func probeImageLogoURL(origin: String) async -> URL? {
    let candidates = ["\(origin)/apple-touch-icon.png", "\(origin)/favicon.ico"]
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 5
    let session = URLSession(configuration: config)
    defer { session.finishTasksAndInvalidate() }

    for raw in candidates {
      guard let url = URL(string: raw) else { continue }
      var req = URLRequest(url: url)
      req.httpMethod = "HEAD"
      req.timeoutInterval = 5
      guard let (_, response) = try? await session.data(for: req),
            let http = response as? HTTPURLResponse,
            (200...299).contains(http.statusCode),
            let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
            contentType.hasPrefix("image/") else {
        continue
      }
      return url
    }
    return nil
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    let nsErr = error as NSError
    if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
      return
    }
    if !hasCommittedNavigation {
      loadError = error.localizedDescription
    }
    finishInitialLoading()
  }

  func webView(
    _ webView: WKWebView,
    didFail navigation: WKNavigation!,
    withError error: Error
  ) {
    let nsErr = error as NSError
    if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
      return
    }
    finishInitialLoading()
  }

  func webView(
    _ webView: WKWebView,
    createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    if let targetURL = navigationAction.request.url,
       let scheme = targetURL.scheme?.lowercased(),
       scheme == "http" || scheme == "https" {
      if allowedHosts.isEmpty || WebHostPolicy.isAllowed(targetURL, patterns: allowedHosts) {
        webView.load(URLRequest(url: targetURL))
      } else {
        NSWorkspace.shared.open(targetURL)
        onExternalLinkOpened?(targetURL)
      }
    }
    return nil
  }
}

struct PluginWKWebViewRepresentable: NSViewRepresentable {
  let initialURL: URL
  let appearanceMode: AppAppearanceMode
  let handoffEnabled: Bool
  let allowedHosts: [String]
  let isHidden: Bool
  let controller: PluginWebController

  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.preferences.isElementFullscreenEnabled = true
    config.mediaTypesRequiringUserActionForPlayback = []
    config.defaultWebpagePreferences.allowsContentJavaScript = true

    let contentController = WKUserContentController()
    let modeName = appearanceMode == .light ? "light" : "dark"
    let themeScript = WKUserScript(
      source: AdaptiveWebThemeScript.source(initialMode: modeName),
      injectionTime: .atDocumentStart,
      forMainFrameOnly: true
    )
    contentController.addUserScript(themeScript)

    let handoffScript = WKUserScript(
      source: WebMediaHandoffScript.source(initiallyEnabled: handoffEnabled),
      injectionTime: .atDocumentStart,
      forMainFrameOnly: false
    )
    contentController.addUserScript(handoffScript)
    contentController.add(
      WeakScriptMessageHandler(delegate: controller),
      name: WebMediaHandoffScript.handlerName
    )
    config.userContentController = contentController

    let webView = WKWebView(frame: .zero, configuration: config)
    webView.allowsBackForwardNavigationGestures = true
    webView.setValue(false, forKey: "drawsBackground")
    webView.appearance = NSAppearance(named: appearanceMode.nsAppearanceName)
    webView.isHidden = isHidden
    controller.isWebViewHidden = isHidden
    webView.customUserAgent =
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    controller.attach(
      webView,
      initialURL: initialURL,
      appearanceMode: appearanceMode,
      handoffEnabled: handoffEnabled,
      allowedHosts: allowedHosts
    )
    return webView
  }

  func updateNSView(_ nsView: WKWebView, context: Context) {
    if context.coordinator.lastIsHidden != isHidden {
      context.coordinator.lastIsHidden = isHidden
      nsView.isHidden = isHidden
      controller.isWebViewHidden = isHidden
      if isHidden {
        controller.pauseAllMedia()
      } else {
        nsView.needsDisplay = true
      }
    }
    if context.coordinator.lastAppearance != appearanceMode {
      context.coordinator.lastAppearance = appearanceMode
      controller.applyTheme(appearanceMode)
    }
    if context.coordinator.lastHandoffEnabled != handoffEnabled {
      context.coordinator.lastHandoffEnabled = handoffEnabled
      controller.setHandoffEnabled(handoffEnabled)
    }
    if controller.allowedHosts != allowedHosts {
      controller.allowedHosts = allowedHosts
    }
    if context.coordinator.lastInitialURL != initialURL {
      context.coordinator.lastInitialURL = initialURL
      controller.setHomeURL(initialURL)
      controller.load(initialURL, showInitialVeil: true)
    }
  }

  func makeCoordinator() -> Coordinator {
    Coordinator(
      lastInitialURL: initialURL,
      lastAppearance: appearanceMode,
      lastHandoffEnabled: handoffEnabled,
      lastIsHidden: isHidden
    )
  }

  static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
    nsView.configuration.userContentController.removeScriptMessageHandler(forName: WebMediaHandoffScript.handlerName)
    nsView.stopLoading()
    nsView.pauseAllMediaPlayback(completionHandler: nil)
    nsView.closeAllMediaPresentations(completionHandler: nil)
    nsView.navigationDelegate = nil
    nsView.uiDelegate = nil
    nsView.loadHTMLString("", baseURL: nil)
  }

  final class Coordinator {
    var lastInitialURL: URL
    var lastAppearance: AppAppearanceMode
    var lastHandoffEnabled: Bool
    var lastIsHidden: Bool
    init(
      lastInitialURL: URL,
      lastAppearance: AppAppearanceMode,
      lastHandoffEnabled: Bool,
      lastIsHidden: Bool
    ) {
      self.lastInitialURL = lastInitialURL
      self.lastAppearance = lastAppearance
      self.lastHandoffEnabled = lastHandoffEnabled
      self.lastIsHidden = lastIsHidden
    }
  }
}

struct PluginWebStageView: View {
  @Environment(PlayerModel.self) private var model
  let session: PluginWebSession
  var isHidden: Bool = false

  @State private var controller = PluginWebController()
  @State private var isFallbackSearchPresented = false
  @State private var fallbackURLInput = ""
  @FocusState private var isFallbackFieldFocused: Bool

  private var originPlugin: InstalledPlugin? {
    session.originPluginID.flatMap { model.pluginManager.plugin(for: $0) }
  }

  private var pluginSearchAction: PluginAction? {
    guard let plugin = originPlugin else { return nil }
    return model.pluginManager.effectiveChannelActions(for: plugin)
      .first { $0.inputPrompt != nil }
  }

  private var displayTitle: String {
    if !controller.pageTitle.isEmpty {
      return controller.pageTitle
    }
    if let title = session.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
      return title
    }
    return controller.currentURL?.host ?? session.initialURL.host ?? ""
  }

  private var activeURL: URL {
    controller.currentURL ?? session.initialURL
  }

  var body: some View {
    ZStack {
      VStack(spacing: 0) {
        topBar

        ZStack {
          Theme.canvas

          PluginWKWebViewRepresentable(
            initialURL: session.initialURL,
            appearanceMode: model.appearanceMode,
            handoffEnabled: model.webVideoHandoffEnabled,
            allowedHosts: session.allowedHosts,
            isHidden: isHidden,
            controller: controller
          )
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .opacity(controller.isInitialLoading || controller.loadError != nil ? 0 : 1)
          .animation(.easeOut(duration: 0.25), value: controller.isInitialLoading)

          if let errorMessage = controller.loadError {
            errorStateView(message: errorMessage)
              .transition(.opacity)
          } else if controller.isInitialLoading {
            loadingVeil
              .transition(.opacity)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.25), value: controller.isInitialLoading)
        .animation(.easeOut(duration: 0.20), value: controller.loadError)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Theme.canvas)

      if let pendingInput = model.pluginManager.pendingActionInput {
        PluginActionInputModalHost(pending: pendingInput)
          .zIndex(20)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
      } else if isFallbackSearchPresented {
        fallbackSearchModal
          .zIndex(20)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
      }
    }
    .animation(.spring(response: 0.24, dampingFraction: 0.88), value: model.pluginManager.pendingActionInput?.id)
    .animation(.spring(response: 0.24, dampingFraction: 0.88), value: isFallbackSearchPresented)
    .onAppear {
      controller.onMediaHandoff = { [weak controller] payload in
        controller?.pauseAllMedia()
        let fallbackTitle = payload.title ?? displayTitle
        let fallbackReferrer = payload.referrer ?? activeURL.absoluteString
        model.openWebHandoffVideo(
          urls: payload.urls,
          title: fallbackTitle,
          referrer: fallbackReferrer,
          userAgent: payload.userAgent,
          subtitleURLs: payload.subtitleURLs,
          isLikelyAd: payload.isLikelyAd,
          posterURL: payload.posterURL
        )
      }
      controller.onCompanionMediaDiscovered = { url in
        model.appendWebHandoffCompanionIfNeeded(
          url: url,
          referrer: activeURL.absoluteString,
          userAgent: nil
        )
      }
      controller.onExternalLinkOpened = { _ in
        model.showOSD(icon: "safari", text: "已在默认浏览器打开外部链接")
      }
    }
    .onChange(of: model.webHandoffFallbackEvent?.id) { _, _ in
      guard let event = model.webHandoffFallbackEvent else { return }
      controller.fallbackToWebPlayer(url: event.url)
    }
    .onChange(of: model.webStageReturnToListEvent) { _, newValue in
      guard newValue != nil else { return }
      model.webStageReturnToListEvent = nil
      if !controller.returnToListPage() {
        model.closeWebStage()
      }
    }
    .onDisappear {
      controller.onMediaHandoff = nil
      controller.onCompanionMediaDiscovered = nil
      controller.onExternalLinkOpened = nil
      controller.detach()
    }
  }

  private var topBar: some View {
    let backLabel = originPlugin?.manifest.effectiveBrand.displayName ?? "返回"

    return ZStack(alignment: .center) {
      Text(displayTitle)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Theme.primaryText)
        .lineLimit(1)
        .truncationMode(.middle)
        .padding(.horizontal, 210)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)

      HStack(spacing: 8) {
        PluginIconButton(
          icon: "xmark",
          helpText: "关闭并返回\(backLabel) (⇧⌘H)"
        ) {
          model.closeWebStage()
        }

        Rectangle()
          .fill(Theme.surfaceBorder.opacity(0.6))
          .frame(width: 1, height: 14)
          .padding(.horizontal, 2)

        PluginIconButton(
          icon: "chevron.backward",
          helpText: "后退",
          disabled: !controller.canGoBack
        ) {
          controller.goBack()
        }

        PluginIconButton(
          icon: "chevron.forward",
          helpText: "前进",
          disabled: !controller.canGoForward
        ) {
          controller.goForward()
        }

        PluginIconButton(
          icon: "minimal.home",
          helpText: "返回主页"
        ) {
          controller.goHome()
        }

        PluginIconButton(
          icon: "arrow.clockwise",
          helpText: "刷新",
          isLoading: controller.isLoading && !controller.isInitialLoading,
          disabled: controller.isLoading && !controller.isInitialLoading
        ) {
          controller.reload()
        }

        Spacer(minLength: 12)

        if !model.webVideoHandoffEnabled && controller.hasDetectableVideo {
          PluginPillButton(
            icon: "play.rectangle",
            title: "原生播放"
          ) {
            controller.triggerManualHandoff()
          }
          .transition(.opacity.combined(with: .scale(scale: 0.94)))
        }

        if let plugin = originPlugin,
           let subscribeActionID = plugin.manifest.webSubscribeActionID,
           !subscribeActionID.isEmpty {
          let isSubscribed = isCurrentSiteSubscribed(in: plugin)
          PluginPillButton(
            icon: isSubscribed ? "checkmark" : "plus",
            title: isSubscribed ? "已订阅" : "订阅",
            isLoading: model.isWebSubscribeRunning,
            disabled: model.isWebSubscribeRunning
          ) {
            toggleWebSubscribe(plugin: plugin, actionID: subscribeActionID)
          }
        }

        PluginIconButton(
          icon: "magnifyingglass",
          helpText: pluginSearchAction?.title ?? "搜索"
        ) {
          triggerSearch()
        }

        PluginIconButton(
          icon: model.appearanceMode.toggleIcon,
          helpText: model.appearanceMode.toggleTooltip
        ) {
          withAnimation(.easeInOut(duration: 0.25)) {
            model.toggleAppearanceMode(showOSD: false)
          }
        }

        Menu {
          Button {
            let next = !model.webVideoHandoffEnabled
            model.webVideoHandoffEnabled = next
            controller.setHandoffEnabled(next)
          } label: {
            if model.webVideoHandoffEnabled {
              Label("自动在内置播放器中打开", systemImage: "checkmark")
            } else {
              Label("自动在内置播放器中打开", systemImage: "play.rectangle")
            }
          }

          Divider()

          Button {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(activeURL.absoluteString, forType: .string)
            model.showOSD(icon: "link", text: "已复制链接")
          } label: {
            Label("复制链接", systemImage: "link")
          }

          Button {
            NSWorkspace.shared.open(activeURL)
          } label: {
            Label("在默认浏览器中打开", systemImage: "safari")
          }
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Theme.pillBg))
            .overlay(Circle().stroke(Theme.surfaceBorder, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 28, height: 28)
        .pointerCursor()
        .help("更多操作")
      }
      .padding(.horizontal, 20)
      .animation(.easeOut(duration: 0.2), value: controller.hasDetectableVideo)
    }
    .frame(height: 44)
    .padding(.top, model.isFullscreen ? 6 : 30)
    .background(Theme.canvas)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(Theme.surfaceBorder.opacity(0.45))
        .frame(height: 1)
    }
    .contentShape(Rectangle())
    .onTapGesture(count: 2) {
      model.handleVideoDoubleClick()
    }
  }

  private func isCurrentSiteSubscribed(in plugin: InstalledPlugin) -> Bool {
    let feeds = model.pluginManager.feedState(for: plugin.id, filterID: "feeds").videos
    let current = activeURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let currentNoSlash = current.hasSuffix("/") ? String(current.dropLast()) : current
    return feeds.contains { item in
      let raw = item.canonicalURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      let rawNoSlash = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
      return rawNoSlash == currentNoSlash
    }
  }

  private func toggleWebSubscribe(plugin: InstalledPlugin, actionID: String) {
    guard !model.isWebSubscribeRunning else { return }
    let targetURL = activeURL
    let host = targetURL.host ?? targetURL.absoluteString
    var params: [String: Any] = [
      "url": targetURL.absoluteString,
      "title": displayTitle,
      "author": host,
    ]
    if let img = controller.pageSiteLogoURL, !img.isEmpty {
      params["imageURL"] = img
    }
    model.isWebSubscribeRunning = true
    Task { @MainActor in
      defer { model.isWebSubscribeRunning = false }
      do {
        let result = try await model.pluginManager.runAction(
          actionID: actionID,
          plugin: plugin,
          video: nil,
          params: params
        )
        let isSub = result.isSubscribed ?? true
        let msg = result.message?.trimmingCharacters(in: .whitespacesAndNewlines)
        model.showOSD(
          icon: isSub ? "checkmark.circle.fill" : "minus.circle",
          text: (msg?.isEmpty == false) ? msg! : (isSub ? "已订阅" : "已取消订阅")
        )
        if result.refreshFeed == true {
          model.pluginManager.refresh(pluginID: plugin.id)
        }
      } catch {
        model.showOSD(icon: "exclamationmark.triangle", text: error.localizedDescription)
      }
    }
  }

  private func triggerSearch() {
    if let plugin = originPlugin, let searchAction = pluginSearchAction {
      model.runPluginAction(searchAction, plugin: plugin)
    } else {
      fallbackURLInput = activeURL.absoluteString
      isFallbackSearchPresented = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
        isFallbackFieldFocused = true
      }
    }
  }

  private var fallbackSearchModal: some View {
    let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    let fieldShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    let trimmed = fallbackURLInput.trimmingCharacters(in: .whitespacesAndNewlines)

    return ZStack {
      Theme.modalScrim
        .ignoresSafeArea()
        .onTapGesture {
          isFallbackSearchPresented = false
        }

      VStack(alignment: .leading, spacing: 14) {
        Text("打开链接")
          .font(.headline)
          .foregroundStyle(Theme.primaryText)

        TextField("输入网址…", text: $fallbackURLInput)
          .textFieldStyle(.plain)
          .font(.callout)
          .foregroundStyle(Theme.primaryText)
          .focused($isFallbackFieldFocused)
          .onSubmit {
            submitFallbackURL()
          }
          .padding(.horizontal, 12)
          .frame(height: 40)
          .background(fieldShape.fill(Theme.surface))
          .overlay(
            fieldShape.stroke(
              isFallbackFieldFocused ? Theme.accent.opacity(0.75) : Theme.surfaceBorder,
              lineWidth: isFallbackFieldFocused ? 1.2 : 0.75
            )
          )

        HStack(spacing: 8) {
          Spacer()
          EnergyActionButton(title: "取消") {
            isFallbackSearchPresented = false
          }
          .keyboardShortcut(.cancelAction)
          EnergyPrimaryButton(title: "打开", disabled: trimmed.isEmpty) {
            submitFallbackURL()
          }
        }
        .padding(.top, 2)
      }
      .padding(20)
      .frame(width: 420)
      .energySurface(cardShape, style: .floating)
      .overlay(cardShape.stroke(Theme.surfaceBorderStrong, lineWidth: 1))
      .shadow(color: Theme.shadowColor, radius: 18, y: 8)
    }
  }

  private func submitFallbackURL() {
    let trimmed = fallbackURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
    isFallbackSearchPresented = false
    isFallbackFieldFocused = false
    guard !trimmed.isEmpty else { return }

    let normalized: String
    if trimmed.contains("://") {
      normalized = trimmed
    } else if !trimmed.contains(" ") && trimmed.contains(".") {
      normalized = "https://\(trimmed)"
    } else {
      return
    }
    if let url = URL(string: normalized),
       let scheme = url.scheme?.lowercased(),
       scheme == "http" || scheme == "https" {
      if session.allowedHosts.isEmpty || WebHostPolicy.isAllowed(url, patterns: session.allowedHosts) {
        controller.load(url, showInitialVeil: true)
      } else {
        model.showOSD(icon: "hand.raised", text: "仅支持打开当前频道允许的网页")
      }
    }
  }

  private var loadingVeil: some View {
    ZStack {
      EnergyChannelBackdrop()

      ProgressView()
        .controlSize(.regular)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func errorStateView(message: String) -> some View {
    VStack(spacing: 14) {
      Image(systemName: "exclamationmark.triangle")
        .font(.system(size: 30, weight: .light))
        .foregroundStyle(Theme.secondaryText)
      Text("无法加载内容")
        .font(.headline)
        .foregroundStyle(Theme.primaryText)
      Text(message)
        .font(.caption)
        .foregroundStyle(Theme.secondaryText)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
      EnergyActionButton(title: "重新加载") {
        controller.retry()
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 64)
    .background(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .fill(Theme.surfaceLow)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(Theme.surfaceBorder, lineWidth: 1)
    )
    .padding(.horizontal, 36)
  }
}
