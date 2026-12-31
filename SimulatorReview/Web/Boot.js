// One app origin and one active layout. The simulator scheme selects the first frame.
(() => {
  'use strict';
  const requested = document.documentElement.dataset.siteLayout ||
    new URLSearchParams(location.search).get('model') || window.orbidueStart;
  const layout = requested === 'Duo' ? 'Duo' : 'iPhone';
  document.documentElement.dataset.app = layout;
  document.getElementById('css-'+layout).media = 'all';

  // Migrate once. Keep both legacy keyspaces untouched, even when IDs collide.
  try {
    const target = 'orbidue.simulator.';
    const books = '1.29.books.v1';
    const marker = target+'import.v52';
    if (localStorage.getItem(marker) || localStorage.getItem(target+books)) return;
    const candidates = ['orbidue.iphone-standard.', 'orbidue.public-demo.'].map(prefix=>{
      const payload = localStorage.getItem(prefix+books);
      let lib;
      try { lib = JSON.parse(payload); } catch {}
      const valid = lib?.v === 1 && Array.isArray(lib.books) && Array.isArray(lib.full?.items);
      return {prefix,payload:valid?payload:null};
    });
    const [phone,duo] = candidates;
    let chosen = candidates[layout==='Duo'?1:0];
    if (phone.payload && duo.payload && phone.payload !== duo.payload) {
      // A native prompt is needed before the JS ledger starts reading its store.
      chosen = window.confirm('两份旧账本不同。两种机型将共用一份起始数据。确定选标准 iPhone，取消选 Duo。旧数据均保留。\n\nChoose a starting ledger for both layouts. OK uses iPhone. Cancel uses Duo. Both originals are kept.') ? phone : duo;
    } else if (!chosen.payload) {
      chosen = candidates.find(x=>x.payload) || candidates.find(x=>localStorage.getItem(x.prefix+'preferences.v2')) || chosen;
    }
    const suffixes=['preferences.v2','1.29.current','1.29.widget40.book','1.29.mine','1.29.demo',books];
    for (const suffix of suffixes) {
      const value = suffix===books?chosen.payload:localStorage.getItem(chosen.prefix+suffix);
      if (value!==null && localStorage.getItem(target+suffix)===null) localStorage.setItem(target+suffix,value);
    }
    localStorage.setItem(marker,chosen.prefix);
  } catch (error) {
    console.warn('Orbidue could not import previous local preferences.',error.name);
  }
})();
