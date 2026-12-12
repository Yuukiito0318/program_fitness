import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { ConfirmContext, type ConfirmOptions } from './confirm'
import './confirm-dialog.css'

type Pending = ConfirmOptions & { resolve: (ok: boolean) => void }

/** Shows the confirmation dialog for useConfirm() (components/confirm.ts). Placed once around the whole app. */
export function ConfirmProvider({ children }: { children: ReactNode }) {
  const [pending, setPending] = useState<Pending | null>(null)

  const confirm = useCallback(
    (options: ConfirmOptions) =>
      new Promise<boolean>((resolve) => {
        setPending((current) => {
          current?.resolve(false) // a dialog that is somehow still open counts as cancelled
          return { ...options, resolve }
        })
      }),
    [],
  )

  const finish = useCallback((ok: boolean) => {
    setPending((current) => {
      current?.resolve(ok)
      return null
    })
  }, [])

  return (
    <ConfirmContext.Provider value={confirm}>
      {children}
      {pending && <ConfirmDialog key={pending.message} options={pending} onFinish={finish} />}
    </ConfirmContext.Provider>
  )
}

/**
 * Built on <dialog> + showModal(): the rest of the page becomes inert (cannot be clicked or reached with Tab), and
 * Esc fires "cancel". Focus moves into the dialog when it opens and back to the element that opened it on close.
 */
function ConfirmDialog({ options, onFinish }: { options: ConfirmOptions; onFinish: (ok: boolean) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const cancelRef = useRef<HTMLButtonElement>(null)
  const confirmRef = useRef<HTMLButtonElement>(null)
  const [heading, ...rest] = options.message.split('\n')
  const description = rest.join('\n')

  useEffect(() => {
    const dialog = dialogRef.current
    if (!dialog) return
    const opener = document.activeElement instanceof HTMLElement ? document.activeElement : null
    dialog.showModal()
    // Dangerous actions start on キャンセル, so pressing Enter by habit does not carry them out.
    ;(options.danger ? cancelRef : confirmRef).current?.focus()
    return () => {
      if (dialog.open) dialog.close()
      opener?.focus()
    }
  }, [options.danger])

  return (
    <dialog
      ref={dialogRef}
      className="confirm-dialog"
      aria-labelledby="confirm-dialog-heading"
      aria-describedby={description ? 'confirm-dialog-description' : undefined}
      onCancel={(e) => {
        e.preventDefault() // Esc: close through React so the promise resolves as cancelled
        onFinish(false)
      }}
      onKeyDown={(e) => {
        // Tab / Shift+Tab go round the two buttons only (never on to the browser's address bar).
        if (e.key !== 'Tab') return
        const first = cancelRef.current
        const last = confirmRef.current
        if (e.shiftKey && document.activeElement === first) {
          e.preventDefault()
          last?.focus()
        } else if (!e.shiftKey && document.activeElement === last) {
          e.preventDefault()
          first?.focus()
        }
      }}
    >
      <h2 id="confirm-dialog-heading" className="confirm-dialog-heading">
        {heading}
      </h2>
      {description && (
        <p id="confirm-dialog-description" className="confirm-dialog-description">
          {description}
        </p>
      )}
      <div className="confirm-dialog-actions">
        <button ref={cancelRef} type="button" className="button secondary" onClick={() => onFinish(false)}>
          キャンセル
        </button>
        <button
          ref={confirmRef}
          type="button"
          className={options.danger ? 'button danger-solid' : 'button'}
          onClick={() => onFinish(true)}
        >
          {options.confirmLabel}
        </button>
      </div>
    </dialog>
  )
}
