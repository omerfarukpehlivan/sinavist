#!/usr/bin/env node
// Hukuki metinleri tek kaynaktan (docs/legal/*.md) web ve mobil için üretir.
//
//   node tools/legal/build_legal_texts.mjs          # dosyaları üret
//   node tools/legal/build_legal_texts.mjs --check  # üretilmiş dosyalar güncel mi? (CI)
//
// Kaynak:  docs/legal/{gizlilik,kullanim-kosullari,cerez-politikasi}.md
//          docs/legal/legal-config.json ({{alan}} değerleri)
// Çıktı:   lib/core/legal/legal_texts.g.dart            (mobil)
//          ../sinavist-web/src/domain/legal-texts.generated.ts (web, depo yan yanaysa)
//
// Markdown alt kümesi: "# Başlık", "## Bölüm", paragraf, "- madde",
// son satırda "Son güncelleme: ...". Elle düzenleme yapılmaz; kaynağı değiştirip yeniden üretin.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const repoRoot = path.resolve(import.meta.dirname, '..', '..');
const legalDir = path.join(repoRoot, 'docs', 'legal');
const webRoot = path.resolve(repoRoot, '..', 'sinavist-web');
const checkOnly = process.argv.includes('--check');

const config = JSON.parse(fs.readFileSync(path.join(legalDir, 'legal-config.json'), 'utf8'));
const placeholderLabels = {
  controllerName: 'veri sorumlusunun adı soyadı veya unvanı',
  controllerAddress: 'veri sorumlusunun açık adresi',
  contactEmail: 'iletişim e-postası',
  website: 'web sitesi',
  lastUpdated: 'güncelleme tarihi',
};

function fill(text) {
  return text.replace(/\{\{(\w+)\}\}/g, (_, key) => {
    if (!(key in placeholderLabels)) throw new Error(`Bilinmeyen alan: {{${key}}}`);
    const value = String(config[key] ?? '').trim();
    return value || `[DOLDURULACAK: ${placeholderLabels[key]}]`;
  });
}

/** @returns {{title:string, intro:Block[], sections:{heading:string, blocks:Block[]}[], lastUpdated:string}} */
function parse(file) {
  const lines = fill(fs.readFileSync(path.join(legalDir, file), 'utf8')).split(/\r?\n/);
  const doc = { title: '', intro: [], sections: [], lastUpdated: '' };
  let target = doc.intro;
  let paragraph = [];
  const flush = () => {
    if (paragraph.length) target.push({ type: 'p', text: paragraph.join(' ') });
    paragraph = [];
  };
  for (const raw of lines) {
    const line = raw.trim();
    if (!line) { flush(); continue; }
    if (line.startsWith('# ')) { flush(); doc.title = line.slice(2).trim(); continue; }
    if (line.startsWith('## ')) {
      flush();
      const section = { heading: line.slice(3).trim(), blocks: [] };
      doc.sections.push(section);
      target = section.blocks;
      continue;
    }
    const updated = line.match(/^Son güncelleme:\s*(.+)$/);
    if (updated) { flush(); doc.lastUpdated = updated[1].trim(); continue; }
    if (line.startsWith('- ')) {
      flush();
      const last = target[target.length - 1];
      if (last?.type === 'ul') last.items.push(line.slice(2).trim());
      else target.push({ type: 'ul', items: [line.slice(2).trim()] });
      continue;
    }
    paragraph.push(line);
  }
  flush();
  if (!doc.title || !doc.sections.length || !doc.lastUpdated) {
    throw new Error(`${file}: başlık, bölüm veya "Son güncelleme" satırı eksik.`);
  }
  return doc;
}

const docs = {
  privacy: parse('gizlilik.md'),
  terms: parse('kullanim-kosullari.md'),
  cookies: parse('cerez-politikasi.md'),
};

const banner = 'ÜRETİLMİŞ DOSYA — elle düzenlemeyin. Kaynak: kadro/docs/legal/*.md, üretici: node tools/legal/build_legal_texts.mjs';

// ---------- Mobil (Dart) ----------
function toPlainText(doc) {
  const blockText = (b) => (b.type === 'p' ? b.text : b.items.map((i) => `• ${i}`).join('\n'));
  const parts = doc.intro.map(blockText);
  for (const s of doc.sections) {
    parts.push([s.heading.toLocaleUpperCase('tr-TR'), ...s.blocks.map(blockText)].join('\n'));
  }
  return parts.join('\n\n');
}
function dartString(text) {
  if (text.includes("'''")) throw new Error("Metin ''' içeremez.");
  return `r'''\n${text}\n'''`;
}
const dart = `// ${banner}
// ignore_for_file: lines_longer_than_80_chars

/// Hukuki metinlerin mobil karşılığı (Gizlilik/KVKK, Kullanım Koşulları).
class LegalTexts {
  LegalTexts._();

  static const String lastUpdated = '${docs.privacy.lastUpdated}';

  static const String privacyTitle = '${docs.privacy.title}';
  static const String privacyBody = ${dartString(toPlainText(docs.privacy))};

  static const String termsTitle = '${docs.terms.title}';
  static const String termsBody = ${dartString(toPlainText(docs.terms))};
}
`;

// ---------- Web (TypeScript) ----------
const ts = `// ${banner}

export type LegalBlock =
  | { type: "p"; text: string }
  | { type: "ul"; items: readonly string[] };

export interface LegalDoc {
  title: string;
  intro: readonly LegalBlock[];
  sections: readonly { heading: string; blocks: readonly LegalBlock[] }[];
  lastUpdated: string;
}

export const PRIVACY_DOC: LegalDoc = ${JSON.stringify(docs.privacy, null, 2)};

export const TERMS_DOC: LegalDoc = ${JSON.stringify(docs.terms, null, 2)};

export const COOKIE_DOC: LegalDoc = ${JSON.stringify(docs.cookies, null, 2)};
`;

// `dart format` ile aynı biçimde üret; aksi hâlde biçimlendirme sonrası --check bozulur.
const formattedDart = execFileSync('dart', ['format', '--stdin-name=legal_texts.g.dart'], {
  input: dart,
  encoding: 'utf8',
});

const outputs = [[path.join(repoRoot, 'lib', 'core', 'legal', 'legal_texts.g.dart'), formattedDart]];
if (fs.existsSync(webRoot)) {
  outputs.push([path.join(webRoot, 'src', 'domain', 'legal-texts.generated.ts'), ts]);
} else {
  console.warn(`Uyarı: ${webRoot} bulunamadı; web çıktısı atlandı.`);
}

let stale = false;
for (const [file, content] of outputs) {
  const current = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null;
  if (current === content) continue;
  if (checkOnly) { console.error(`Güncel değil: ${path.relative(repoRoot, file)}`); stale = true; continue; }
  fs.writeFileSync(file, content);
  console.log(`Yazıldı: ${path.relative(repoRoot, file)}`);
}
const missing = JSON.stringify(docs).match(/\[DOLDURULACAK: [^\]]+\]/g);
if (missing) console.warn(`Uyarı: doldurulmamış alanlar var → ${[...new Set(missing)].join(', ')} (docs/legal/legal-config.json)`);
if (stale) process.exit(1);
