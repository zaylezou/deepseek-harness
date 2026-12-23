/** Session-list metadata projection definition registered by `SessionQueryEngine`. */

import type { SessionEvent } from '@deepseek-ai/dsh-session'
import type { ProjectionDefinition } from '@deepseek-ai/dsh-session-projection'
import { z } from 'zod'
import type { SessionListMetadata } from './types.ts'

const sessionListMetadataSchema: z.ZodType<SessionListMetadata> = z.object({
  blank: z.boolean(),
  lastPromptAt: z.number().nullable(),
  lastActivityAt: z.number().nullable().optional(),
})

/**
 * Advance blankness, human-prompt recency, and conversation activity without
 * retaining history.
 */
function applySessionListMetadata(
  state: SessionListMetadata,
  event: SessionEvent,
): SessionListMetadata {
  const prompt = event.type === 'user/message' && event.data.source.kind === 'user'
  const blank = state.blank && event.type !== 'turn/start'
  const lastPromptAt = prompt ? event.time : state.lastPromptAt
  // Recency covers both sides of the conversation: the human prompt that starts
  // a turn and the assistant message that closes one. Injected context kinds
  // stay out — they ride every turn and are not activity.
  const lastActivityAt = prompt || event.type === 'assistant/message'
    ? Math.max(state.lastActivityAt ?? state.lastPromptAt ?? 0, event.time)
    : state.lastActivityAt
  return blank === state.blank && lastPromptAt === state.lastPromptAt
    && lastActivityAt === state.lastActivityAt
    ? state
    : { blank, lastPromptAt, lastActivityAt }
}

/**
 * Blankness, latest human-prompt time, and latest conversation activity folded
 * per Session; persisted at state version 1.
 */
export const sessionListMetadataDefinition = {
  key: 'sessionListMetadata',
  stateSchema: sessionListMetadataSchema,
  init: () => ({ blank: true, lastPromptAt: null, lastActivityAt: null }),
  apply: applySessionListMetadata,
  wire: { viewSchema: sessionListMetadataSchema, view: state => state },
  stateVersion: 1,
} satisfies ProjectionDefinition<'sessionListMetadata', SessionListMetadata>
