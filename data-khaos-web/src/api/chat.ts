import { get, post } from './request'
import type { ChatAnswer, ChatQaRecord, PageResult, RegisteredChatQuery } from '@/types'

/** 自然语言问数（只读，仅调用已登记契约） */
export function askQuestion(question: string, projectId?: string) {
  return post<ChatAnswer>('/chat/query', { question, projectId })
}

/** 已登记的问数口径 */
export function listChatQueries() {
  return get<RegisteredChatQuery[]>('/chat/queries')
}

/** 我的问数留痕 */
export function pageChatRecords(params: { current: number; size: number }) {
  return get<PageResult<ChatQaRecord>>('/chat/records', params)
}
