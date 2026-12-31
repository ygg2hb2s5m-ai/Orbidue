// Small bridge for the bundled demo. Shared navigation and storage for both v63 layouts.
(() => {
  'use strict';
  const root = document.documentElement;
  const shell = document.getElementById('shell-'+root.dataset.app);
  document.body.insertBefore(shell.content,document.body.firstChild);
  document.querySelectorAll('template[id^="shell-"]').forEach(t=>t.remove());
  const standard = root.dataset.app === 'iPhone';
  const send = (action, payload = {}) => {
    const bridge = window.webkit?.messageHandlers?.orbidue;
    if (typeof bridge?.postMessage !== 'function') return false;
    try {
      bridge.postMessage({ action, ...payload });
      return true;
    } catch {
      return false;
    }
  };
  let sharing = false, reportTimer, expiry;
  const finishShare = status => {
    if (!sharing) return;
    sharing = false;
    clearTimeout(expiry);
    root.dataset.fileShare = status;
    document.querySelectorAll('[data-file-pending]').forEach(el => {
      el.removeAttribute('aria-busy');
      el.removeAttribute('data-file-pending');
      el.disabled = false;
      if (status === 'completed') el.dataset.fileSaved = '';
    });
    reportTimer = setTimeout(() => {
      document.querySelectorAll('[data-file-saved]').forEach(el => el.removeAttribute('data-file-saved'));
    }, 2400);
  };
  const shareFile = (filename, content, legacy = false) => {
    if (typeof filename !== 'string' || typeof content !== 'string' ||
        filename.startsWith('.') || /[\/:\\\p{Cc}\p{Cf}]/u.test(filename) ||
        !(filename.endsWith('.csv') || (!legacy && filename.endsWith('.json'))) ||
        new TextEncoder().encode(filename).length >= 220) return false;
    if (sharing) return true;
    if (!(legacy ? send('exportCSV', {filename, csv: content}) : send('shareFile', {filename, content}))) return false;
    clearTimeout(reportTimer);
    sharing = true;
    root.dataset.fileShare = 'pending';
    const action = filename.endsWith('.csv') ? 'export50' : 'backup57';
    document.querySelectorAll('[data-file-saved]').forEach(el => el.removeAttribute('data-file-saved'));
    document.querySelectorAll('[data-do="' + action + '"]').forEach(el => {
      el.dataset.filePending = '';
      el.setAttribute('aria-busy', 'true');
      el.disabled = true;
    });
    // Only the native completion handler may mark the handoff as successful.
    expiry = setTimeout(() => finishShare('expired'), 300000);
    return true;
  };
  const theme = document.querySelector('meta[name="theme-color"]');
  function updateAppearance() {
    const light = standard && root.hasAttribute('data-focus') && theme.content === '#f6f7fb';
    root.toggleAttribute('data-host-light', light);
    send('appearance', { light, duo: !standard });
  }
  new MutationObserver(updateAppearance).observe(theme, {attributes:true,attributeFilter:['content']});
  document.addEventListener('DOMContentLoaded', updateAppearance);
  window.addEventListener('pageshow', updateAppearance);
  if (!navigator.vibrate && window.webkit?.messageHandlers?.orbidue) {
    Object.defineProperty(navigator, 'vibrate', { value: () => send('selection') });
  }
  if (!standard) {
    const stage = document.querySelector('.duo-canvas');
    stage.addEventListener('dblclick', event => {
      if (event.target === stage) window.orbidueHost.toggleTools();
    });
  }
  window.orbidueHost = Object.freeze({
    shareFile, finishShare,
    shareCSV(filename, csv) { return shareFile(filename, csv, true); },
    toggleTools() {
      root.toggleAttribute('data-focus');
      updateAppearance();
      window.dispatchEvent(new Event('resize'));
    },
    // Do not report a successful load until the app has created the actual navigation.
    readiness() {
      const pose = document.getElementById('dc-phone')?.dataset.pose;
      const tabs = document.querySelectorAll('#dc-tabs [data-tab]').length;
      const covers = Object.keys(window.orbidueCovers || {}).length;
      const view = document.getElementById('dc-view');
      const ready = tabs === 5 && covers === 72 && !!view?.childElementCount && !!pose;
      return {ready, pose:pose || '', tabs, covers};
    }
  });
})();
