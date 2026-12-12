import { createContext, useContext } from 'react'

export type ConfirmOptions = {
  /** The text of the former confirm(): the first line is the heading, the rest the explanation. */
  message: string
  /** Label of the button that carries out the action (e.g. 「退会する」). */
  confirmLabel: string
  /** Actions that delete, stop or cannot be undone: the button uses the danger colour. */
  danger?: boolean
}

export const ConfirmContext = createContext<((options: ConfirmOptions) => Promise<boolean>) | null>(null)

/**
 * Confirmation dialog shared by the user and admin screens (replaces window.confirm; ConfirmDialog.tsx).
 * Usage: `const confirm = useConfirm()` then `if (!(await confirm({ message, confirmLabel }))) return`.
 * Resolves true only when the action button is pressed; キャンセル, Esc and closing resolve false.
 */
export function useConfirm() {
  const confirm = useContext(ConfirmContext)
  if (!confirm) throw new Error('useConfirm must be used inside <ConfirmProvider>')
  return confirm
}
