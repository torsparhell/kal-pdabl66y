// Svart ny fane. Er bryteren slått av, sendes fanen videre til Chromes egen ny fane-side.
chrome.storage.sync.get({ 'tv.nyfane.svart': true }, (d) => {
  if (!d['tv.nyfane.svart']) chrome.tabs.update({ url: 'chrome://new-tab-page' });
});
