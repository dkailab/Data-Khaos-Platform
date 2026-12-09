import { format } from 'sql-formatter'

/** 支持的方言；Flink SQL 用通用 SQL 规则即可（避免库不支持 flink 关键字）。 */
const DIALECTS = new Set(['mysql', 'spark', 'sqlite', 'postgresql', 'transactsql'])
const DIALECT_ALIASES: Record<string, string> = { flink: 'sql', hql: 'sql' }

/**
 * 一键格式化 SQL（Flink SQL 优先，失败时原样返回，避免破坏用户输入）。
 */
export function formatSql(sql: string, language = 'SQL'): string {
  const raw = (sql ?? '').trim()
  if (!raw) return sql
  const dialect = DIALECT_ALIASES[language.toLowerCase()] ?? language.toLowerCase()

  // 日期/时间字面量（如 2026-11-18、2026-11-18T10:00:00）先占位，避免被当作减法表达式拆开
  const preserved: string[] = []
  const guarded = raw.replace(
    /\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2})?)?/g,
    match => {
      const token = `__DK_TS_${preserved.length}__`
      preserved.push(match)
      return token
    })

  try {
    const formatted = format(guarded, {
      language: DIALECTS.has(dialect) ? (dialect as never) : 'sql',
      tabWidth: 2,
      keywordCase: 'upper',
      linesBetweenQueries: 2
    })
    return formatted.replace(/__DK_TS_(\d+)__/g, (_, i) => preserved[Number(i)])
  } catch {
    return sql
  }
}
