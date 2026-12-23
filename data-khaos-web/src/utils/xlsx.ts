/**
 * 极简 XLSX 导出工具（无第三方依赖）：生成标准 OpenXML 工作簿（单工作表），
 * 采用 ZIP Store（不压缩）打包，可由 Excel / WPS / LibreOffice 正常打开。
 */

type CellValue = string | number | boolean | null | undefined

const encoder = new TextEncoder()

function xmlEscape(v: string): string {
  return v
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;')
}

function colName(index: number): string {
  // 0 -> A, 25 -> Z, 26 -> AA
  let n = index + 1
  let s = ''
  while (n > 0) {
    const rem = (n - 1) % 26
    s = String.fromCharCode(65 + rem) + s
    n = Math.floor((n - 1) / 26)
  }
  return s
}

function cellXml(ref: string, raw: CellValue, header = false): string {
  const style = header ? ' s="1"' : ''
  if (raw === null || raw === undefined || raw === '') return `<c r="${ref}"${style}/>`
  if (!header && typeof raw === 'number' && Number.isFinite(raw)) {
    return `<c r="${ref}"><v>${raw}</v></c>`
  }
  if (!header && typeof raw === 'boolean') {
    return `<c r="${ref}" t="b"><v>${raw ? 1 : 0}</v></c>`
  }
  const text = xmlEscape(String(raw).slice(0, 32767))
  return `<c r="${ref}"${style} t="inlineStr"><is><t xml:space="preserve">${text}</t></is></c>`
}

function buildSheetXml(headers: string[], rows: CellValue[][]): string {
  const colCount = Math.max(headers.length, 1)
  const cols = `<cols><col min="1" max="${colCount}" width="18" customWidth="1"/></cols>`
  const lines: string[] = []
  const headerCells = headers.map((h, ci) => cellXml(`${colName(ci)}1`, h, true)).join('')
  lines.push(`<row r="1">${headerCells}</row>`)
  rows.forEach((row, ri) => {
    const r = ri + 2
    const cells = headers
      .map((_, ci) => cellXml(`${colName(ci)}${r}`, row[ci]))
      .join('')
    lines.push(`<row r="${r}">${cells}</row>`)
  })
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    + '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    + cols + `<sheetData>${lines.join('')}</sheetData></worksheet>`
}

const CONTENT_TYPES = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
  + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
  + '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
  + '<Default Extension="xml" ContentType="application/xml"/>'
  + '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
  + '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
  + '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
  + '</Types>'

const ROOT_RELS = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
  + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
  + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
  + '</Relationships>'

const WORKBOOK_RELS = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
  + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
  + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
  + '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
  + '</Relationships>'

const STYLES = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
  + '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
  + '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
  + '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
  + '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
  + '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
  + '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
  + '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
  + '</styleSheet>'

function buildWorkbookXml(sheetName: string): string {
  const safe = xmlEscape((sheetName || 'Sheet1').replace(/[\\/?*[\]:]/g, ' ').slice(0, 31) || 'Sheet1')
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    + '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    + `<sheets><sheet name="${safe}" sheetId="1" r:id="rId1"/></sheets></workbook>`
}

/* ==================== 极简 ZIP（Store，无压缩） ==================== */

const CRC_TABLE = (() => {
  const table = new Uint32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    table[n] = c >>> 0
  }
  return table
})()

function crc32(bytes: Uint8Array): number {
  let crc = 0xffffffff
  for (let i = 0; i < bytes.length; i++) crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8)
  return (crc ^ 0xffffffff) >>> 0
}

interface ZipEntry {
  name: string
  data: Uint8Array
  crc: number
  offset: number
}

function buildZip(files: { name: string; content: string }[]): Blob {
  const chunks: Uint8Array[] = []
  const entries: ZipEntry[] = []
  let offset = 0
  const now = new Date()
  const dosTime = ((now.getHours() & 0x1f) << 11) | ((now.getMinutes() & 0x3f) << 5) | ((now.getSeconds() >> 1) & 0x1f)
  const dosDate = (((now.getFullYear() - 1980) & 0x7f) << 9) | (((now.getMonth() + 1) & 0x0f) << 5) | (now.getDate() & 0x1f)
  const push = (u: Uint8Array) => { chunks.push(u); offset += u.length }

  for (const f of files) {
    const nameBytes = encoder.encode(f.name)
    const data = encoder.encode(f.content)
    const crc = crc32(data)
    const header = new Uint8Array(30 + nameBytes.length)
    const dv = new DataView(header.buffer)
    dv.setUint32(0, 0x04034b50, true)
    dv.setUint16(4, 20, true) // version needed
    dv.setUint16(6, 0x0800, true) // UTF-8 filename flag
    dv.setUint16(8, 0, true) // method: store
    dv.setUint16(10, dosTime, true)
    dv.setUint16(12, dosDate, true)
    dv.setUint32(14, crc, true)
    dv.setUint32(18, data.length, true)
    dv.setUint32(22, data.length, true)
    dv.setUint16(26, nameBytes.length, true)
    dv.setUint16(28, 0, true)
    header.set(nameBytes, 30)
    entries.push({ name: f.name, data, crc, offset })
    push(header)
    push(data)
  }

  const centralStart = offset
  for (const e of entries) {
    const nameBytes = encoder.encode(e.name)
    const cd = new Uint8Array(46 + nameBytes.length)
    const dv = new DataView(cd.buffer)
    dv.setUint32(0, 0x02014b50, true)
    dv.setUint16(4, 20, true) // version made by
    dv.setUint16(6, 20, true)
    dv.setUint16(8, 0x0800, true)
    dv.setUint16(10, 0, true)
    dv.setUint16(12, dosTime, true)
    dv.setUint16(14, dosDate, true)
    dv.setUint32(16, e.crc, true)
    dv.setUint32(20, e.data.length, true)
    dv.setUint32(24, e.data.length, true)
    dv.setUint16(28, nameBytes.length, true)
    dv.setUint16(30, 0, true) // extra
    dv.setUint16(32, 0, true) // comment
    dv.setUint16(34, 0, true) // disk
    dv.setUint16(36, 0, true) // internal attrs
    dv.setUint32(38, 0, true) // external attrs
    dv.setUint32(42, e.offset, true)
    cd.set(nameBytes, 46)
    push(cd)
  }
  const centralSize = offset - centralStart
  const eocd = new Uint8Array(22)
  const dv = new DataView(eocd.buffer)
  dv.setUint32(0, 0x06054b50, true)
  dv.setUint16(4, 0, true)
  dv.setUint16(6, 0, true)
  dv.setUint16(8, entries.length, true)
  dv.setUint16(10, entries.length, true)
  dv.setUint32(12, centralSize, true)
  dv.setUint32(16, centralStart, true)
  dv.setUint16(20, 0, true)
  push(eocd)

  return new Blob(chunks as BlobPart[], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' })
}

/** 生成 XLSX Blob：headers 为表头，rows 为二维数据（数字保持数值类型，其余作为文本） */
export function buildXlsxBlob(headers: string[], rows: CellValue[][], sheetName = 'Sheet1'): Blob {
  const sheetXml = buildSheetXml(headers, rows)
  return buildZip([
    { name: '[Content_Types].xml', content: CONTENT_TYPES },
    { name: '_rels/.rels', content: ROOT_RELS },
    { name: 'xl/workbook.xml', content: buildWorkbookXml(sheetName) },
    { name: 'xl/_rels/workbook.xml.rels', content: WORKBOOK_RELS },
    { name: 'xl/styles.xml', content: STYLES },
    { name: 'xl/worksheets/sheet1.xml', content: sheetXml },
  ])
}

/** 下载 XLSX 文件 */
export function downloadXlsx(filename: string, sheetName: string, headers: string[], rows: CellValue[][]) {
  const blob = buildXlsxBlob(headers, rows, sheetName)
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = filename.endsWith('.xlsx') ? filename : `${filename}.xlsx`
  a.click()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}