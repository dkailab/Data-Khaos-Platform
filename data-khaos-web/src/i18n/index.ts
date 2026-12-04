import { createI18n } from 'vue-i18n'
import zhCN from './locales/zh-CN'
import enUS from './locales/en-US'

export const SUPPORTED_LOCALES = ['zh-CN', 'en-US'] as const
export type AppLocale = (typeof SUPPORTED_LOCALES)[number]

const STORAGE_KEY = 'dk_locale'

export const LOCALE_LABELS: Record<AppLocale, string> = {
  'zh-CN': '中文',
  'en-US': 'English',
}

function initialLocale(): AppLocale {
  const saved = localStorage.getItem(STORAGE_KEY)
  if (saved === 'zh-CN' || saved === 'en-US') return saved
  // 默认保持中文，避免已有用户升级后被自动切到英文。
  return 'zh-CN'
}

export const i18n = createI18n({
  legacy: false,
  locale: initialLocale(),
  fallbackLocale: 'zh-CN',
  // 导航标题直接以中文原文作 key，中文包可以为空；缺 key 时返回原文即正确文案，
  // 因此关闭缺失告警，避免控制台噪音。
  missingWarn: false,
  fallbackWarn: false,
  messages: {
    'zh-CN': zhCN,
    'en-US': enUS,
  },
})

export function setLocale(locale: AppLocale) {
  i18n.global.locale.value = locale
  localStorage.setItem(STORAGE_KEY, locale)
  document.documentElement.lang = locale
}

export function getLocale(): AppLocale {
  return i18n.global.locale.value as AppLocale
}

/** 非组件环境（路由守卫、请求拦截器）使用的翻译函数。 */
export function translate(key: string): string {
  return i18n.global.t(key) as string
}

document.documentElement.lang = initialLocale()
