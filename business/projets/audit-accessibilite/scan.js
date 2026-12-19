#!/usr/bin/env node
// Scanner d'accessibilité : Playwright + axe-core, rapport en français.
// Usage : node scan.js urls.txt [--out rapports] [--delay 3000]
//         node scan.js https://exemple.fr https://autre.fr
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const AXE_PATH = require.resolve('axe-core/axe.min.js');
const AXE_SRC = fs.readFileSync(AXE_PATH, 'utf8');
const FR = JSON.parse(fs.readFileSync(path.join(path.dirname(AXE_PATH), 'locales', 'fr.json'), 'utf8'));

// Correspondance INDICATIVE règle axe -> critère RGAA (à confirmer par un audit manuel).
const RGAA = {
  'image-alt': '1.1', 'input-image-alt': '1.1', 'area-alt': '1.1', 'svg-img-alt': '1.1',
  'frame-title': '2.1', 'color-contrast': '3.2', 'link-name': '6.1', 'document-title': '8.5',
  'html-has-lang': '8.3', 'html-lang-valid': '8.4', 'heading-order': '9.1', 'empty-heading': '9.1',
  'label': '11.1', 'button-name': '11.9', 'bypass': '12.7', 'select-name': '11.1',
};
const IMPACT_ORDER = { critical: 4, serious: 3, moderate: 2, minor: 1 };
const IMPACT_FR = { critical: 'critique', serious: 'sérieux', moderate: 'modéré', minor: 'mineur' };

function parseArgs(argv) {
  const opts = { out: 'rapports', delay: 3000, targets: [] };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--out') opts.out = argv[++i];
    else if (argv[i] === '--delay') opts.delay = Number(argv[++i]);
    else if (/^https?:\/\//.test(argv[i])) opts.targets.push(argv[i]);
    else if (fs.existsSync(argv[i])) {
      opts.targets.push(...fs.readFileSync(argv[i], 'utf8').split(/\r?\n/).map(s => s.trim()).filter(s => /^https?:\/\//.test(s)));
    }
  }
  return opts;
}

const slug = u => u.replace(/^https?:\/\//, '').replace(/[^a-z0-9]+/gi, '-').replace(/^-|-$/g, '').slice(0, 80);
const sleep = ms => new Promise(r => setTimeout(r, ms));
const trunc = (s, n) => (s.length > n ? s.slice(0, n) + '…' : s);

async function scanOne(browser, url) {
  const page = await browser.newPage();
  try {
    await page.goto(url, { waitUntil: 'load', timeout: 30000 });
    await page.evaluate(AXE_SRC);
    const result = await page.evaluate(async (fr) => {
      axe.configure({ locale: fr });
      return await axe.run(document, { runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'] } });
    }, FR);
    return {
      url, ok: true, date: new Date().toISOString(),
      violations: result.violations.map(v => ({
        id: v.id, impact: v.impact, help: v.help, description: v.description, helpUrl: v.helpUrl,
        wcag: v.tags.filter(t => /^wcag\d{3,}$/.test(t)).map(t => t.replace('wcag', '').split('').join('.')),
        rgaa: RGAA[v.id] || null,
        nodes: v.nodes.map(n => ({ target: n.target.join(' '), html: trunc(n.html, 200) })),
      })),
      aVerifier: result.incomplete.length,
      reglesPassees: result.passes.length,
    };
  } catch (e) {
    return { url, ok: false, date: new Date().toISOString(), error: String(e.message || e).split('\n')[0] };
  } finally {
    await page.close();
  }
}

function rank(violations) {
  return [...violations].sort((a, b) =>
    (IMPACT_ORDER[b.impact] - IMPACT_ORDER[a.impact]) || (b.nodes.length - a.nodes.length));
}

function report(r) {
  if (!r.ok) return `# Rapport indisponible\n\nURL : ${r.url}\nErreur : ${r.error}\n`;
  const v = rank(r.violations);
  const counts = {};
  v.forEach(x => { counts[x.impact] = (counts[x.impact] || 0) + 1; });
  const resume = Object.keys(IMPACT_ORDER).sort((a, b) => IMPACT_ORDER[b] - IMPACT_ORDER[a])
    .filter(k => counts[k]).map(k => `${counts[k]} ${IMPACT_FR[k]}${counts[k] > 1 && k !== 'serious' ? 's' : ''}`).join(', ') || 'aucune';
  let md = `# Pré-diagnostic d'accessibilité\n\n**Site** : ${r.url}\n**Date** : ${r.date.slice(0, 10)}\n**Règles en défaut** : ${v.length} (${resume})\n**Points à vérifier à la main** : ${r.aVerifier}\n\n`;
  md += `> Ce document est un pré-diagnostic automatique de la page indiquée. Il détecte une partie seulement des critères d'accessibilité. Il ne constitue ni un audit RGAA complet ni une attestation de conformité, et n'a aucune valeur d'avis juridique.\n\n`;
  if (!v.length) md += `Aucun défaut détecté automatiquement sur cette page. Cela ne prouve pas la conformité.\n`;
  md += v.slice(0, 3).map((x, i) => {
    let s = `## Défaut ${i + 1} : ${x.help}\n\n- Gravité : ${IMPACT_FR[x.impact]}\n- Éléments concernés : ${x.nodes.length}\n- Référence WCAG : ${x.wcag.join(', ') || 'n/a'}${x.rgaa ? `\n- Critère RGAA (indicatif) : ${x.rgaa}` : ''}\n- Explication : ${x.description}\n- Exemple :\n\n\`\`\`html\n${x.nodes[0].html}\n\`\`\`\n`;
    return s;
  }).join('\n');
  if (v.length > 3) md += `\n## Autres défauts détectés\n\n` + v.slice(3).map(x => `- ${x.help} (${IMPACT_FR[x.impact]}, ${x.nodes.length} élément${x.nodes.length > 1 ? 's' : ''})`).join('\n') + '\n';
  return md;
}

(async () => {
  const opts = parseArgs(process.argv.slice(2));
  if (!opts.targets.length) { console.error('Usage : node scan.js urls.txt | <url>... [--out dossier] [--delay ms]'); process.exit(1); }
  fs.mkdirSync(opts.out, { recursive: true });
  const browser = await chromium.launch();
  const rows = [['url', 'ok', 'regles_en_defaut', 'critiques', 'serieux', 'defaut_principal', 'erreur']];
  for (let i = 0; i < opts.targets.length; i++) {
    const url = opts.targets[i];
    const r = await scanOne(browser, url);
    const name = slug(url);
    fs.writeFileSync(path.join(opts.out, `${name}.json`), JSON.stringify(r, null, 2));
    fs.writeFileSync(path.join(opts.out, `${name}.md`), report(r));
    const v = r.ok ? rank(r.violations) : [];
    rows.push([url, r.ok, v.length, v.filter(x => x.impact === 'critical').length, v.filter(x => x.impact === 'serious').length, v[0] ? v[0].id : '', r.error || '']);
    console.log(`${r.ok ? 'OK ' : 'ERR'} ${url}${r.ok ? ` — ${v.length} règles en défaut` : ` — ${r.error}`}`);
    if (i < opts.targets.length - 1) await sleep(opts.delay);
  }
  fs.writeFileSync(path.join(opts.out, 'resume.csv'), rows.map(r => r.map(c => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n') + '\n');
  await browser.close();
})();
