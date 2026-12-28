(() => {
  const marked = [
    'shreddit-post[nsfw]:not([nsfw="false"])',
    'shreddit-post[over-18]:not([over-18="false"])',
    '[data-nsfw="true"]',
    '[data-over18="true"]',
    ".thing.over18",
    '[slot="nsfw-badge"]',
    '[data-testid="nsfw-badge"]',
    '.Post [aria-label="NSFW"]',
    '.Post [title="NSFW"]',
  ].join(",");
  const gates = [
    'shreddit-content-gate[reason="nsfw"]',
    'shreddit-content-gate[reason="over18"]',
    '[data-testid="content-gate"]',
    ".interstitial.over18",
    'form[action*="/over18"]',
  ].join(",");
  let left = false;
  let scheduled = false;

  function filter() {
    scheduled = false;
    if (left) return;
    let redirect = BrowserLimits.redirect(location.href, browserLimitsConfig);
    if (!redirect && document.querySelector(gates))
      redirect = browserLimitsConfig.multi;
    if (redirect) {
      left = true;
      location.replace(redirect);
      return;
    }
    for (const marker of document.querySelectorAll(marked)) {
      const post = marker.closest("shreddit-post, .thing, .Post, article");
      // Removing rather than blurring leaves no reveal control to activate.
      (post || marker).remove();
    }
  }

  new MutationObserver(() => {
    if (scheduled || left) return;
    scheduled = true;
    requestAnimationFrame(filter);
  }).observe(document, {
    subtree: true,
    childList: true,
    attributes: true,
    attributeFilter: [
      "nsfw",
      "over-18",
      "data-nsfw",
      "data-over18",
      "reason",
      "class",
      "slot",
      "aria-label",
      "title",
      "data-testid",
    ],
  });
  chrome.runtime.onMessage.addListener((message) => {
    if (message.type === "browser-limits-navigation") filter();
  });
  addEventListener("popstate", filter);
  addEventListener("pageshow", filter);
  filter();
})();
