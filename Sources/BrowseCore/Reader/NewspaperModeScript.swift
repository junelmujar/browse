import Foundation

/// Generates self-contained JavaScript/CSS for Browse's per-site Text-Only Newspaper Mode.
/// Renders articles as a clean, image-free broadsheet newspaper overlay, and automatically
/// switches to a crisp numbered Wire Index layout for link-aggregator sites like Hacker News.
public enum NewspaperModeScript {
    public static let overlayElementID = "browse-newspaper-overlay"
    public static let styleElementID = "browse-newspaper-style"
    public static let preloadCurtainStyleID = "browse-newspaper-preload-curtain"

    /// Document-start script that hides raw page content behind the newspaper paper tone
    /// before first paint and applies Newspaper Mode as soon as DOMContentLoaded fires,
    /// eliminating FOUC on page loads and navigations.
    public static var documentStartPreloadScript: String {
        """
        (function() {
            const CURTAIN_ID = '\(preloadCurtainStyleID)';
            function installCurtain() {
                if (document.getElementById(CURTAIN_ID)) return;
                const s = document.createElement('style');
                s.id = CURTAIN_ID;
                s.textContent = `
                    html:not(.browse-newspaper-active) {
                        background: #F5F1E8 !important;
                    }
                    html:not(.browse-newspaper-active) body {
                        visibility: hidden !important;
                        opacity: 0 !important;
                    }
                `;
                (document.head || document.documentElement).appendChild(s);
            }

            installCurtain();

            function runApply() {
                try {
                    \(applyScript)
                } finally {
                    const curtain = document.getElementById(CURTAIN_ID);
                    if (curtain) curtain.remove();
                }
            }

            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', runApply, { once: true });
            } else {
                runApply();
            }

            window.addEventListener('load', function() {
                const curtain = document.getElementById(CURTAIN_ID);
                if (curtain) curtain.remove();
            }, { once: true });
        })();
        """
    }

    /// JavaScript that activates newspaper text-only mode on the current document.
    public static var applyScript: String {
        """
        (function() {
            if (!document.body) return;
            const OVERLAY_ID = '\(overlayElementID)';
            const STYLE_ID = '\(styleElementID)';
            const CURTAIN_ID = '\(preloadCurtainStyleID)';

            function removeExisting() {
                const old = document.getElementById(OVERLAY_ID);
                if (old) old.remove();
                const oldStyle = document.getElementById(STYLE_ID);
                if (oldStyle) oldStyle.remove();
            }

            function pickArticleRoot() {
                const selectors = ['article', 'main', '[role="main"]', '.post-content', '.article-body', '.entry-content'];
                let best = null;
                let bestLen = 0;
                for (const sel of selectors) {
                    const nodes = document.querySelectorAll(sel);
                    for (const node of nodes) {
                        const textLen = (node.innerText || '').trim().length;
                        if (textLen > bestLen) {
                            bestLen = textLen;
                            best = node;
                        }
                    }
                }
                if (best && bestLen >= 250) return best;
                return document.body;
            }

            function hostOf(href) {
                try {
                    const u = new URL(href, window.location.href);
                    return (u.hostname || '').replace(/^www\\./, '');
                } catch (_) {
                    return '';
                }
            }

            function isUtilityLink(text, href) {
                const t = text.trim().toLowerCase();
                if (!href || href.startsWith('javascript:') || href.startsWith('#') || href.startsWith('mailto:')) return true;
                if (t.length < 3) return true;
                const noise = new Set([
                    'hide', 'flag', 'past', 'web', 'login', 'logout', 'submit', 'more', 'reply',
                    'parent', 'next', 'prev', 'previous', 'up', 'vote', 'upvote', 'downvote',
                    'share', 'save', 'report', 'guidelines', 'faq', 'lists', 'api', 'security',
                    'legal', 'apply to yc', 'contact', 'new', 'threads', 'comments', 'ask', 'show', 'jobs'
                ]);
                if (noise.has(t)) return true;
                if (/^\\d+\\s+(point|points|comment|comments|minute|minutes|hour|hours|day|days)/.test(t)) return true;
                if (/^from\\?site=/.test(href) || href.includes('vote?id=') || href.includes('hide?id=')) return true;
                return false;
            }

            function extractHackerNewsEntries() {
                const rows = document.querySelectorAll('tr.athing');
                if (!rows || rows.length < 3) return null;
                const items = [];
                rows.forEach(row => {
                    const titleAnchor = row.querySelector('.titleline > a, a.storylink, td.title a');
                    if (!titleAnchor) return;
                    const title = (titleAnchor.innerText || titleAnchor.textContent || '').replace(/\\s+/g, ' ').trim();
                    const href = titleAnchor.href || titleAnchor.getAttribute('href') || '';
                    if (!title || !href) return;

                    let metaText = '';
                    let discussHref = '';
                    let discussLabel = '';
                    const nextRow = row.nextElementSibling;
                    if (nextRow) {
                        const sub = nextRow.querySelector('.subtext, .subline');
                        if (sub) {
                            const score = sub.querySelector('.score');
                            const age = sub.querySelector('.age');
                            const parts = [];
                            if (score && score.textContent) parts.push(score.textContent.trim());
                            if (age && age.textContent) parts.push(age.textContent.trim());
                            metaText = parts.join(' · ');

                            const subLinks = sub.querySelectorAll('a');
                            for (const a of subLinks) {
                                const txt = (a.textContent || '').trim();
                                if (/comment|discuss/i.test(txt)) {
                                    discussHref = a.href || a.getAttribute('href') || '';
                                    discussLabel = txt;
                                }
                            }
                        }
                    }

                    items.push({
                        title: title,
                        href: href,
                        host: hostOf(href),
                        meta: metaText,
                        discussHref: discussHref,
                        discussLabel: discussLabel
                    });
                });
                return items.length >= 3 ? items : null;
            }

            function extractGeneralLinkIndex(root) {
                const anchors = (root || document.body).querySelectorAll('a[href]');
                const items = [];
                const seenHref = new Set();

                anchors.forEach(a => {
                    if (a.closest('nav, header, footer, [role="navigation"], [role="banner"], [role="contentinfo"]')) {
                        return;
                    }
                    const href = a.href || a.getAttribute('href') || '';
                    const text = (a.innerText || a.textContent || '').replace(/\\s+/g, ' ').trim();
                    if (isUtilityLink(text, href)) return;
                    if (text.length < 8 && !a.closest('h1, h2, h3, h4, li, td')) return;
                    if (seenHref.has(href)) return;
                    seenHref.add(href);

                    items.push({
                        title: text,
                        href: href,
                        host: hostOf(href),
                        meta: '',
                        discussHref: '',
                        discussLabel: ''
                    });
                });
                return items;
            }

            function shouldUseLinkIndex(root) {
                if (extractHackerNewsEntries()) return true;

                const target = root || document.body;
                const paragraphs = Array.from(target.querySelectorAll('p')).filter(p => {
                    if (p.closest('nav, header, footer, aside')) return false;
                    return (p.innerText || '').trim().length >= 80;
                });
                const proseChars = paragraphs.reduce((sum, p) => sum + (p.innerText || '').trim().length, 0);

                // Substantial article prose -> standard newspaper article view
                if (paragraphs.length >= 3 && proseChars >= 550) {
                    return false;
                }

                const links = extractGeneralLinkIndex(target);
                return links.length >= 5;
            }

            function buildLinkIndexFragment(items) {
                const list = document.createElement('ol');
                list.className = 'bn-link-index';

                items.forEach((item, idx) => {
                    const li = document.createElement('li');
                    li.className = 'bn-index-item';

                    const num = document.createElement('span');
                    num.className = 'bn-index-num';
                    num.textContent = String(idx + 1).padStart(2, '0');

                    const body = document.createElement('div');
                    body.className = 'bn-index-body';

                    const link = document.createElement('a');
                    link.className = 'bn-index-link';
                    link.href = item.href;
                    link.textContent = item.title;
                    body.appendChild(link);

                    const metaLine = document.createElement('div');
                    metaLine.className = 'bn-index-meta';
                    const metaBits = [];
                    if (item.host) metaBits.push(item.host);
                    if (item.meta) metaBits.push(item.meta);

                    if (metaBits.length > 0) {
                        const metaSpan = document.createElement('span');
                        metaSpan.textContent = metaBits.join(' · ');
                        metaLine.appendChild(metaSpan);
                    }
                    if (item.discussHref && item.discussLabel) {
                        if (metaBits.length > 0) {
                            metaLine.appendChild(document.createTextNode(' · '));
                        }
                        const discussLink = document.createElement('a');
                        discussLink.className = 'bn-index-discuss';
                        discussLink.href = item.discussHref;
                        discussLink.textContent = item.discussLabel;
                        metaLine.appendChild(discussLink);
                    }
                    if (metaLine.childNodes.length > 0) {
                        body.appendChild(metaLine);
                    }

                    li.appendChild(num);
                    li.appendChild(body);
                    list.appendChild(li);
                });

                return list;
            }

            function firstSrcFromSrcset(srcset) {
                if (!srcset) return '';
                const first = srcset.split(',')[0] || '';
                return first.trim().split(/\\s+/)[0] || '';
            }

            function resolveImageSrc(img) {
                if (!img) return '';
                const candidates = [
                    img.getAttribute('data-src'),
                    img.getAttribute('data-lazy-src'),
                    img.getAttribute('data-original'),
                    img.getAttribute('data-actualsrc'),
                    img.getAttribute('src'),
                    firstSrcFromSrcset(img.getAttribute('data-srcset')),
                    firstSrcFromSrcset(img.getAttribute('srcset'))
                ];
                const picture = img.closest('picture');
                if (picture) {
                    const sourceEl = picture.querySelector('source[srcset]');
                    if (sourceEl) candidates.push(firstSrcFromSrcset(sourceEl.getAttribute('srcset')));
                }
                for (const raw of candidates) {
                    const val = (raw || '').trim();
                    if (!val) continue;
                    if (val.startsWith('javascript:') || val.startsWith('data:image/svg+xml') || val.startsWith('data:image/gif;base64,R0lGOD')) continue;
                    try {
                        return new URL(val, window.location.href).href;
                    } catch (_) {
                        continue;
                    }
                }
                return '';
            }

            function buildImageFigure(imgEl, captionText, seenImgSrc) {
                if (!imgEl) return null;
                if (imgEl.getAttribute('aria-hidden') === 'true' || imgEl.getAttribute('role') === 'presentation') return null;
                const attrW = parseInt(imgEl.getAttribute('width') || '0', 10);
                const attrH = parseInt(imgEl.getAttribute('height') || '0', 10);
                if ((attrW > 0 && attrW < 48) || (attrH > 0 && attrH < 48)) return null;

                const src = resolveImageSrc(imgEl);
                if (!src || seenImgSrc.has(src)) return null;
                seenImgSrc.add(src);

                const fig = document.createElement('figure');
                fig.className = 'bn-figure';

                const img = document.createElement('img');
                img.className = 'bn-img';
                img.loading = 'lazy';
                img.decoding = 'async';
                img.src = src;
                const alt = (imgEl.getAttribute('alt') || '').trim();
                if (alt) img.alt = alt;
                fig.appendChild(img);

                if (captionText) {
                    const cap = document.createElement('figcaption');
                    cap.className = 'bn-figcaption';
                    cap.textContent = captionText;
                    fig.appendChild(cap);
                }
                return fig;
            }

            function sanitizeClone(source) {
                const clone = source.cloneNode(true);
                const stripSelectors = [
                    'script', 'style', 'noscript', 'template', 'iframe', 'frame', 'frameset',
                    'svg', 'canvas', 'video', 'audio', 'object', 'embed',
                    'nav', 'header', 'footer', 'aside', 'form', 'button', 'input', 'select', 'textarea',
                    '[role="navigation"]', '[role="banner"]', '[role="contentinfo"]', '[role="complementary"]',
                    '.ad', '.ads', '.advertisement', '.sidebar', '.cookie-banner', '.newsletter'
                ];
                for (const sel of stripSelectors) {
                    clone.querySelectorAll(sel).forEach(el => el.remove());
                }

                const allowed = new Set(['H1','H2','H3','H4','P','BLOCKQUOTE','UL','OL','LI','PRE','CODE','A','STRONG','B','EM','I','HR','BR']);
                const fragment = document.createDocumentFragment();
                const blocks = clone.querySelectorAll('h1, h2, h3, h4, p, blockquote, ul, ol, pre, figure, img');

                if (blocks.length > 0) {
                    const seenText = new Set();
                    const seenImgSrc = new Set();
                    blocks.forEach(block => {
                        const tag = block.tagName.toUpperCase();
                        if (tag === 'FIGURE') {
                            const img = block.querySelector('img');
                            const capEl = block.querySelector('figcaption');
                            const capText = capEl ? (capEl.innerText || capEl.textContent || '').replace(/\\s+/g, ' ').trim() : '';
                            const fig = buildImageFigure(img, capText, seenImgSrc);
                            if (fig) fragment.appendChild(fig);
                            return;
                        }
                        if (tag === 'IMG') {
                            if (block.closest('figure')) return;
                            const fig = buildImageFigure(block, '', seenImgSrc);
                            if (fig) fragment.appendChild(fig);
                            return;
                        }
                        if (block.closest('figcaption')) return;

                        const text = (block.innerText || '').replace(/\\s+/g, ' ').trim();
                        if (!text || text.length < 2) return;
                        if (seenText.has(text)) return;
                        seenText.add(text);

                        const out = document.createElement(tag === 'H1' ? 'h2' : tag.toLowerCase());
                        if (tag === 'UL' || tag === 'OL') {
                            block.querySelectorAll('li').forEach(li => {
                                const liText = (li.innerText || '').replace(/\\s+/g, ' ').trim();
                                if (liText) {
                                    const newLi = document.createElement('li');
                                    newLi.textContent = liText;
                                    out.appendChild(newLi);
                                }
                            });
                            if (out.children.length > 0) fragment.appendChild(out);
                        } else if (tag === 'PRE') {
                            out.textContent = block.innerText || '';
                            fragment.appendChild(out);
                        } else {
                            copyInlineNodes(block, out, allowed);
                            if ((out.textContent || '').trim().length > 0) {
                                fragment.appendChild(out);
                            }
                        }
                    });
                } else {
                    const rawText = (clone.innerText || '').split(/\\n\\s*\\n/).map(s => s.trim()).filter(Boolean);
                    for (const para of rawText) {
                        const p = document.createElement('p');
                        p.textContent = para;
                        fragment.appendChild(p);
                    }
                }
                return fragment;
            }

            function copyInlineNodes(src, dst, allowed) {
                for (const child of src.childNodes) {
                    if (child.nodeType === Node.TEXT_NODE) {
                        dst.appendChild(document.createTextNode(child.textContent || ''));
                    } else if (child.nodeType === Node.ELEMENT_NODE) {
                        const tag = child.tagName.toUpperCase();
                        if (tag === 'A' && child.getAttribute('href')) {
                            const a = document.createElement('a');
                            a.href = child.href;
                            a.textContent = (child.innerText || '').trim();
                            if (a.textContent) dst.appendChild(a);
                        } else if (tag === 'STRONG' || tag === 'B' || tag === 'EM' || tag === 'I' || tag === 'CODE') {
                            const el = document.createElement(tag.toLowerCase());
                            el.textContent = child.innerText || '';
                            dst.appendChild(el);
                        } else if (allowed.has(tag) || tag === 'SPAN') {
                            copyInlineNodes(child, dst, allowed);
                        }
                    }
                }
            }

            removeExisting();

            const style = document.createElement('style');
            style.id = STYLE_ID;
            style.textContent = `
                html.browse-newspaper-active, html.browse-newspaper-active body {
                    overflow: hidden !important;
                    scrollbar-gutter: auto !important;
                    margin: 0 !important;
                    padding: 0 !important;
                    width: 100% !important;
                    max-width: none !important;
                    border: 0 !important;
                    transform: none !important;
                    filter: none !important;
                    perspective: none !important;
                    contain: none !important;
                    background: #F5F1E8 !important;
                }
                #${OVERLAY_ID} {
                    position: fixed !important;
                    top: 0 !important;
                    right: 0 !important;
                    bottom: 0 !important;
                    left: 0 !important;
                    inset: 0 !important;
                    width: 100% !important;
                    height: 100% !important;
                    max-width: none !important;
                    max-height: none !important;
                    margin: 0 !important;
                    border: 0 !important;
                    transform: none !important;
                    z-index: 2147483647 !important;
                    overflow-x: hidden !important;
                    overflow-y: auto !important;
                    scrollbar-gutter: auto !important;
                    background: #F5F1E8 !important;
                    color: #1A1815 !important;
                    font-family: Georgia, "Iowan Old Style", "Palatino Linotype", "Times New Roman", serif !important;
                    -webkit-font-smoothing: antialiased !important;
                    box-sizing: border-box !important;
                    padding: 18px 28px 72px !important;
                }
                #${OVERLAY_ID} * {
                    box-sizing: border-box !important;
                }
                #${OVERLAY_ID} .bn-sheet {
                    max-width: 960px !important;
                    margin: 0 auto !important;
                    transition: max-width 0.15s ease !important;
                }
                #${OVERLAY_ID}.bn-single-col .bn-sheet {
                    max-width: 720px !important;
                }
                #${OVERLAY_ID} .bn-controls-bar {
                    display: flex !important;
                    justify-content: center !important;
                    align-items: center !important;
                    gap: 10px !important;
                    margin: 0 0 14px 0 !important;
                    padding: 0 !important;
                    width: 100% !important;
                }
                #${OVERLAY_ID} .bn-masthead {
                    border-top: 4px double #1A1815 !important;
                    border-bottom: 1px solid #1A1815 !important;
                    padding: 10px 0 9px !important;
                    margin-bottom: 24px !important;
                    display: flex !important;
                    justify-content: space-between !important;
                    align-items: center !important;
                    gap: 16px !important;
                    font-size: 11.5px !important;
                    letter-spacing: 0.12em !important;
                    text-transform: uppercase !important;
                    color: #4A453E !important;
                }
                #${OVERLAY_ID} .bn-masthead-name {
                    font-weight: 700 !important;
                    color: #1A1815 !important;
                    font-size: 13px !important;
                    text-decoration: none !important;
                }
                #${OVERLAY_ID} a.bn-masthead-name {
                    cursor: pointer !important;
                }
                #${OVERLAY_ID} a.bn-masthead-name:hover {
                    text-decoration: underline !important;
                    text-underline-offset: 3px !important;
                }
                #${OVERLAY_ID} .bn-masthead-right {
                    display: inline-flex !important;
                    align-items: center !important;
                    gap: 14px !important;
                    text-align: right !important;
                }
                #${OVERLAY_ID} .bn-col-toggle {
                    display: inline-flex !important;
                    align-items: center !important;
                    width: auto !important;
                    border: 1px solid rgba(26,24,21,0.35) !important;
                    border-radius: 4px !important;
                    overflow: hidden !important;
                    flex: 0 0 auto !important;
                }
                #${OVERLAY_ID} .bn-col-btn {
                    appearance: none !important;
                    display: inline-flex !important;
                    align-items: center !important;
                    justify-content: center !important;
                    width: auto !important;
                    min-width: 0 !important;
                    max-width: none !important;
                    height: auto !important;
                    flex: 0 0 auto !important;
                    white-space: nowrap !important;
                    border: none !important;
                    margin: 0 !important;
                    padding: 4px 10px !important;
                    background: transparent !important;
                    color: #4A453E !important;
                    font-family: -apple-system, BlinkMacSystemFont, sans-serif !important;
                    font-size: 10px !important;
                    font-weight: 600 !important;
                    letter-spacing: 0.06em !important;
                    text-transform: uppercase !important;
                    line-height: 1.2 !important;
                    cursor: pointer !important;
                }
                #${OVERLAY_ID} .bn-col-btn:hover {
                    background: rgba(26,24,21,0.08) !important;
                    color: #1A1815 !important;
                }
                #${OVERLAY_ID} .bn-col-btn.bn-active {
                    background: #1A1815 !important;
                    color: #F5F1E8 !important;
                }
                #${OVERLAY_ID} .bn-img-toggle {
                    appearance: none !important;
                    display: inline-flex !important;
                    align-items: center !important;
                    justify-content: center !important;
                    width: auto !important;
                    min-width: 0 !important;
                    max-width: none !important;
                    height: auto !important;
                    flex: 0 0 auto !important;
                    white-space: nowrap !important;
                    border: 1px solid rgba(26,24,21,0.35) !important;
                    border-radius: 4px !important;
                    margin: 0 !important;
                    padding: 4px 10px !important;
                    background: transparent !important;
                    color: #4A453E !important;
                    font-family: -apple-system, BlinkMacSystemFont, sans-serif !important;
                    font-size: 10px !important;
                    font-weight: 600 !important;
                    letter-spacing: 0.06em !important;
                    text-transform: uppercase !important;
                    line-height: 1.2 !important;
                    cursor: pointer !important;
                }
                #${OVERLAY_ID} .bn-img-toggle:hover {
                    background: rgba(26,24,21,0.08) !important;
                    color: #1A1815 !important;
                }
                #${OVERLAY_ID} .bn-img-toggle.bn-active {
                    background: #1A1815 !important;
                    border-color: #1A1815 !important;
                    color: #F5F1E8 !important;
                }
                #${OVERLAY_ID}:not(.bn-show-images) .bn-figure {
                    display: none !important;
                }
                #${OVERLAY_ID} .bn-columns .bn-figure {
                    margin: 16px 0 !important;
                    padding: 0 !important;
                    break-inside: avoid !important;
                }
                #${OVERLAY_ID} .bn-columns .bn-img {
                    display: block !important;
                    max-width: 100% !important;
                    width: 100% !important;
                    height: auto !important;
                    border: 1px solid rgba(26,24,21,0.18) !important;
                    background: rgba(26,24,21,0.04) !important;
                }
                #${OVERLAY_ID} .bn-columns .bn-figcaption {
                    margin-top: 6px !important;
                    font-size: 12.5px !important;
                    font-style: italic !important;
                    line-height: 1.4 !important;
                    color: #5C564D !important;
                    text-align: left !important;
                }
                #${OVERLAY_ID} .bn-headline {
                    font-size: clamp(28px, 4vw, 44px) !important;
                    line-height: 1.12 !important;
                    font-weight: 700 !important;
                    letter-spacing: -0.015em !important;
                    margin: 0 0 14px 0 !important;
                    color: #12100E !important;
                }
                #${OVERLAY_ID} .bn-byline {
                    font-size: 13px !important;
                    font-style: italic !important;
                    color: #5C564D !important;
                    padding-bottom: 18px !important;
                    margin-bottom: 24px !important;
                    border-bottom: 1px solid rgba(26,24,21,0.22) !important;
                }
                #${OVERLAY_ID} .bn-columns {
                    font-size: 16.5px !important;
                    line-height: 1.68 !important;
                    color: #1E1C19 !important;
                    text-align: justify !important;
                    hyphens: auto !important;
                    column-count: 2 !important;
                    column-gap: clamp(20px, 3.5vw, 40px) !important;
                    column-rule: 1px solid rgba(26,24,21,0.18) !important;
                }
                #${OVERLAY_ID} .bn-columns p {
                    margin: 0 0 14px 0 !important;
                    break-inside: avoid-column;
                }
                #${OVERLAY_ID} .bn-columns > p:first-of-type::first-letter {
                    float: left !important;
                    font-size: 3.4em !important;
                    line-height: 0.84 !important;
                    padding: 4px 8px 0 0 !important;
                    font-weight: 700 !important;
                    color: #12100E !important;
                }
                #${OVERLAY_ID} .bn-columns h2,
                #${OVERLAY_ID} .bn-columns h3,
                #${OVERLAY_ID} .bn-columns h4 {
                    font-weight: 700 !important;
                    line-height: 1.25 !important;
                    margin: 22px 0 10px 0 !important;
                    color: #12100E !important;
                    text-align: left !important;
                    break-after: avoid !important;
                }
                #${OVERLAY_ID} .bn-columns h2 { font-size: 20px !important; border-top: 1px solid rgba(26,24,21,0.16) !important; padding-top: 12px !important; }
                #${OVERLAY_ID} .bn-columns h3 { font-size: 17.5px !important; }
                #${OVERLAY_ID} .bn-columns blockquote {
                    margin: 16px 0 !important;
                    padding: 4px 0 4px 16px !important;
                    border-left: 2.5px solid #1A1815 !important;
                    font-style: italic !important;
                    color: #3A352E !important;
                    break-inside: avoid !important;
                }
                #${OVERLAY_ID} .bn-columns ul, #${OVERLAY_ID} .bn-columns ol {
                    margin: 0 0 14px 0 !important;
                    padding-left: 22px !important;
                }
                #${OVERLAY_ID} .bn-columns li {
                    margin-bottom: 6px !important;
                }
                #${OVERLAY_ID} .bn-columns a {
                    color: #1A1815 !important;
                    text-decoration: underline !important;
                    text-decoration-color: rgba(26,24,21,0.42) !important;
                    text-underline-offset: 2px !important;
                }
                #${OVERLAY_ID} .bn-columns pre {
                    font-family: ui-monospace, SFMono-Regular, Menlo, monospace !important;
                    font-size: 12.5px !important;
                    line-height: 1.5 !important;
                    background: rgba(26,24,21,0.06) !important;
                    padding: 12px !important;
                    overflow-x: auto !important;
                    white-space: pre-wrap !important;
                    text-align: left !important;
                    break-inside: avoid !important;
                }
                #${OVERLAY_ID} .bn-link-index {
                    list-style: none !important;
                    margin: 0 !important;
                    padding: 0 !important;
                    text-align: left !important;
                    column-count: 2 !important;
                    column-gap: clamp(20px, 3.5vw, 40px) !important;
                    column-rule: 1px solid rgba(26,24,21,0.18) !important;
                }
                #${OVERLAY_ID}.bn-single-col .bn-columns,
                #${OVERLAY_ID}.bn-single-col .bn-link-index {
                    column-count: 1 !important;
                    column-rule: none !important;
                }
                #${OVERLAY_ID} .bn-index-item {
                    display: flex !important;
                    align-items: baseline !important;
                    gap: 12px !important;
                    padding: 10px 0 !important;
                    border-bottom: 1px solid rgba(26,24,21,0.14) !important;
                    break-inside: avoid !important;
                }
                #${OVERLAY_ID} .bn-index-num {
                    font-size: 11.5px !important;
                    font-weight: 700 !important;
                    letter-spacing: 0.06em !important;
                    color: #6B655C !important;
                    min-width: 22px !important;
                    flex-shrink: 0 !important;
                }
                #${OVERLAY_ID} .bn-index-body {
                    flex: 1 !important;
                    min-width: 0 !important;
                }
                #${OVERLAY_ID} .bn-index-link {
                    display: block !important;
                    font-size: 16px !important;
                    line-height: 1.35 !important;
                    font-weight: 600 !important;
                    color: #12100E !important;
                    text-decoration: none !important;
                }
                #${OVERLAY_ID} .bn-index-link:hover {
                    text-decoration: underline !important;
                    text-underline-offset: 2px !important;
                }
                #${OVERLAY_ID} .bn-index-meta {
                    margin-top: 3px !important;
                    font-size: 12px !important;
                    line-height: 1.4 !important;
                    color: #5C564D !important;
                    letter-spacing: 0.01em !important;
                }
                #${OVERLAY_ID} .bn-index-discuss {
                    color: #4A453E !important;
                    text-decoration: underline !important;
                    text-decoration-color: rgba(26,24,21,0.35) !important;
                    text-underline-offset: 2px !important;
                }
            `;

            const root = pickArticleRoot();
            const isLinkIndex = shouldUseLinkIndex(root);
            const hnItems = isLinkIndex ? extractHackerNewsEntries() : null;
            const linkItems = isLinkIndex ? (hnItems || extractGeneralLinkIndex(root)) : null;

            const overlay = document.createElement('div');
            overlay.id = OVERLAY_ID;

            const sheet = document.createElement('article');
            sheet.className = 'bn-sheet';

            const host = (window.location.hostname || 'Web Edition').replace(/^www\\./, '');
            const today = new Date().toLocaleDateString(undefined, { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' });

            const COL_KEY = 'browse-newspaper-columns';
            let savedCols = '2';
            try {
                const stored = window.localStorage.getItem(COL_KEY);
                if (stored === '1' || stored === '2') savedCols = stored;
            } catch (_) {}

            const IMG_KEY = 'browse-newspaper-images';
            let savedImages = false;
            try {
                savedImages = window.localStorage.getItem(IMG_KEY) === '1';
            } catch (_) {}

            const masthead = document.createElement('div');
            masthead.className = 'bn-masthead';
            const hasOrigin = window.location.origin && window.location.origin !== 'null';
            const mastName = document.createElement(hasOrigin ? 'a' : 'span');
            mastName.className = 'bn-masthead-name';
            mastName.textContent = host;
            if (hasOrigin) {
                mastName.href = window.location.origin + '/';
                mastName.title = 'Go to ' + host + ' home page';
            }

            const mastRight = document.createElement('div');
            mastRight.className = 'bn-masthead-right';
            const mastDate = document.createElement('span');
            mastDate.textContent = (isLinkIndex ? 'Wire Index · ' : (savedImages ? 'Edition · ' : 'Text Edition · ')) + today;

            const colToggle = document.createElement('div');
            colToggle.className = 'bn-col-toggle';
            colToggle.setAttribute('role', 'group');
            colToggle.setAttribute('aria-label', 'Column layout');

            const btn1 = document.createElement('button');
            btn1.type = 'button';
            btn1.className = 'bn-col-btn';
            btn1.textContent = '1 Col';
            btn1.title = 'Single-column layout';

            const btn2 = document.createElement('button');
            btn2.type = 'button';
            btn2.className = 'bn-col-btn';
            btn2.textContent = '2 Col';
            btn2.title = 'Two-column layout';

            function applyColumnMode(cols) {
                const isSingle = cols === '1';
                overlay.classList.toggle('bn-single-col', isSingle);
                btn1.classList.toggle('bn-active', isSingle);
                btn2.classList.toggle('bn-active', !isSingle);
                btn1.setAttribute('aria-pressed', String(isSingle));
                btn2.setAttribute('aria-pressed', String(!isSingle));
                try { window.localStorage.setItem(COL_KEY, cols); } catch (_) {}
            }
            btn1.addEventListener('click', function() { applyColumnMode('1'); });
            btn2.addEventListener('click', function() { applyColumnMode('2'); });
            applyColumnMode(savedCols);

            colToggle.appendChild(btn1);
            colToggle.appendChild(btn2);
            mastRight.appendChild(mastDate);

            const controlsBar = document.createElement('div');
            controlsBar.className = 'bn-controls-bar';

            if (!isLinkIndex) {
                const imgBtn = document.createElement('button');
                imgBtn.type = 'button';
                imgBtn.className = 'bn-img-toggle';
                imgBtn.textContent = 'Images';
                imgBtn.title = 'Show or hide article images';

                function applyImagesMode(show) {
                    savedImages = show;
                    overlay.classList.toggle('bn-show-images', show);
                    imgBtn.classList.toggle('bn-active', show);
                    imgBtn.setAttribute('aria-pressed', String(show));
                    mastDate.textContent = (show ? 'Edition · ' : 'Text Edition · ') + today;
                    try { window.localStorage.setItem(IMG_KEY, show ? '1' : '0'); } catch (_) {}
                }
                imgBtn.addEventListener('click', function() { applyImagesMode(!savedImages); });
                applyImagesMode(savedImages);
                controlsBar.appendChild(imgBtn);
            }

            controlsBar.appendChild(colToggle);
            sheet.appendChild(controlsBar);

            masthead.appendChild(mastName);
            masthead.appendChild(mastRight);
            sheet.appendChild(masthead);

            const h1Node = document.querySelector('article h1, main h1, h1');
            const headlineText = (h1Node && h1Node.innerText ? h1Node.innerText.trim() : '') || document.title || host;
            const headline = document.createElement('h1');
            headline.className = 'bn-headline';
            headline.textContent = headlineText;
            sheet.appendChild(headline);

            const byline = document.createElement('div');
            byline.className = 'bn-byline';
            byline.textContent = isLinkIndex && linkItems
                ? linkItems.length + ' links · ' + window.location.href
                : window.location.href;
            sheet.appendChild(byline);

            if (isLinkIndex && linkItems && linkItems.length > 0) {
                sheet.appendChild(buildLinkIndexFragment(linkItems));
            } else {
                const columns = document.createElement('div');
                columns.className = 'bn-columns';
                if (root) {
                    columns.appendChild(sanitizeClone(root));
                }
                sheet.appendChild(columns);
            }

            overlay.appendChild(sheet);

            (document.head || document.documentElement).appendChild(style);
            document.documentElement.classList.add('browse-newspaper-active');
            document.documentElement.style.setProperty('overflow', 'hidden', 'important');
            document.documentElement.style.setProperty('scrollbar-gutter', 'auto', 'important');
            document.documentElement.appendChild(overlay);
            const curtain = document.getElementById(CURTAIN_ID);
            if (curtain) curtain.remove();
        })();
        """
    }

    /// JavaScript that removes the newspaper overlay and restores the live page immediately.
    public static var removeScript: String {
        """
        (function() {
            const overlay = document.getElementById('\(overlayElementID)');
            if (overlay) overlay.remove();
            const style = document.getElementById('\(styleElementID)');
            if (style) style.remove();
            const curtain = document.getElementById('\(preloadCurtainStyleID)');
            if (curtain) curtain.remove();
            document.documentElement.classList.remove('browse-newspaper-active');
            document.documentElement.style.removeProperty('overflow');
            document.documentElement.style.removeProperty('scrollbar-gutter');
        })();
        """
    }
}
