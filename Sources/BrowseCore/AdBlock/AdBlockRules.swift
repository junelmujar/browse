import Foundation

/// Generates native WebKit Content Blocker JSON rules (WKContentRuleListStore)
/// to block ads, trackers, analytics beacons, and common ad containers by default.
public enum AdBlockRuleBuilder {
    public struct Rule: Codable, Equatable, Sendable {
        public struct Trigger: Codable, Equatable, Sendable {
            public let urlFilter: String
            public let loadType: [String]?
            public let resourceType: [String]?

            enum CodingKeys: String, CodingKey {
                case urlFilter = "url-filter"
                case loadType = "load-type"
                case resourceType = "resource-type"
            }

            public init(urlFilter: String, loadType: [String]? = nil, resourceType: [String]? = nil) {
                self.urlFilter = urlFilter
                self.loadType = loadType
                self.resourceType = resourceType
            }
        }

        public struct Action: Codable, Equatable, Sendable {
            public let type: String
            public let selector: String?

            public init(type: String, selector: String? = nil) {
                self.type = type
                self.selector = selector
            }
        }

        public let trigger: Trigger
        public let action: Action

        public init(trigger: Trigger, action: Action) {
            self.trigger = trigger
            self.action = action
        }
    }

    public static let ruleListIdentifier = "com.browse.adblock.default.v1"

    /// High-signal ad networks and ad exchanges blocked on third-party requests.
    public static let adDomains: [String] = [
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "adservice.google.com",
        "pagead2.googlesyndication.com",
        "tpc.googlesyndication.com",
        "adnxs.com",
        "adsrvr.org",
        "advertising.com",
        "amazon-adsystem.com",
        "aax.amazon-adsystem.com",
        "criteo.com",
        "criteo.net",
        "taboola.com",
        "outbrain.com",
        "pubmatic.com",
        "rubiconproject.com",
        "openx.net",
        "casalemedia.com",
        "indexww.com",
        "adroll.com",
        "media.net",
        "revcontent.com",
        "mgid.com",
        "bidswitch.net",
        "sharethrough.com",
        "triplelift.com",
        "smartadserver.com",
        "yieldmo.com",
        "teads.tv",
        "moatads.com",
        "doubleverify.com",
        "adsafeprotected.com",
        "2mdn.net",
        "adform.net",
        "adcolony.com",
        "applovin.com",
        "unityads.unity3d.com",
        "vungle.com",
        "flurry.com",
        "inmobi.com",
        "mopub.com",
        "carbonads.com",
        "buysellads.com"
    ]

    /// Analytics, telemetry, fingerprinting, and cross-site tracking domains blocked on third-party requests.
    public static let trackerDomains: [String] = [
        "google-analytics.com",
        "googletagmanager.com",
        "analytics.google.com",
        "stats.g.doubleclick.net",
        "connect.facebook.net",
        "pixel.facebook.com",
        "tr.snapchat.com",
        "sc-static.net",
        "analytics.tiktok.com",
        "ads-twitter.com",
        "static.ads-twitter.com",
        "analytics.twitter.com",
        "px.ads.linkedin.com",
        "snap.licdn.com",
        "ct.pinterest.com",
        "bat.bing.com",
        "clarity.ms",
        "hotjar.com",
        "static.hotjar.com",
        "fullstory.com",
        "rs.fullstory.com",
        "mixpanel.com",
        "api-js.mixpanel.com",
        "segment.io",
        "cdn.segment.com",
        "api.segment.io",
        "amplitude.com",
        "api.amplitude.com",
        "heap.io",
        "heapanalytics.com",
        "kissmetrics.com",
        "crazyegg.com",
        "mouseflow.com",
        "luckyorange.com",
        "scorecardresearch.com",
        "quantserve.com",
        "chartbeat.com",
        "chartbeat.net",
        "newrelic.com",
        "js-agent.newrelic.com",
        "bam.nr-data.net",
        "browser-intake-datadoghq.com",
        "bugsnag.com",
        "sentry.io",
        "optimizely.com",
        "demdex.net",
        "omtrdc.net",
        "krxd.net",
        "bluekai.com",
        "rlcdn.com",
        "tapad.com",
        "exelator.com",
        "agkn.com",
        "mathtag.com",
        "narrative.io",
        "branch.io",
        "app.link",
        "adjust.com",
        "appsflyer.com",
        "kochava.com",
        "fingerprintjs.com",
        "fpjs.io",
        "mc.yandex.ru"
    ]

    /// Path-based third-party ad/tracker patterns (strictly WebKit-compatible ASCII regex).
    public static let pathPatterns: [String] = [
        "^https?://[^/]+/pagead/",
        "^https?://[^/]+/ads/js/",
        "^https?://[^/]+/adserver/",
        "^https?://[^/]+/gtag/js",
        "^https?://[^/]+/gtm\\.js"
    ]

    /// Cosmetic CSS selectors to collapse common ad slots cleanly.
    public static let cosmeticSelectors: [String] = [
        ".adsbygoogle",
        "ins.adsbygoogle",
        "[id^=\"google_ads_iframe\"]",
        "[id^=\"div-gpt-ad\"]",
        ".taboola-widget",
        "#taboola-below-article-thumbnails",
        ".OUTBRAIN",
        "[data-ad-slot]",
        "[data-ad-client]",
        ".sponsored-content",
        ".ad-banner",
        ".ad-container"
    ]

    public static func buildRules() -> [Rule] {
        var rules: [Rule] = []
        rules.reserveCapacity(adDomains.count + trackerDomains.count + pathPatterns.count + 1)

        for domain in adDomains + trackerDomains {
            let escaped = escapeDomainForWebKitRegex(domain)
            rules.append(
                Rule(
                    trigger: .init(
                        urlFilter: "^https?://([^/]+\\.)?\(escaped)[:/]",
                        loadType: ["third-party"]
                    ),
                    action: .init(type: "block")
                )
            )
        }

        for pattern in pathPatterns {
            rules.append(
                Rule(
                    trigger: .init(
                        urlFilter: pattern,
                        loadType: ["third-party"]
                    ),
                    action: .init(type: "block")
                )
            )
        }

        if !cosmeticSelectors.isEmpty {
            rules.append(
                Rule(
                    trigger: .init(urlFilter: ".*"),
                    action: .init(
                        type: "css-display-none",
                        selector: cosmeticSelectors.joined(separator: ", ")
                    )
                )
            )
        }

        return rules
    }

    public static func buildJSONString() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(buildRules())
        guard let string = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "AdBlockRuleBuilder", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode rules as UTF-8"])
        }
        return string
    }

    public static func escapeDomainForWebKitRegex(_ domain: String) -> String {
        domain.replacingOccurrences(of: ".", with: "\\.")
    }
}
