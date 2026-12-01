import { useCallback, useEffect, useRef, useState, type MouseEvent } from 'react'
import { useLocation } from 'react-router'

/**
 * Open / close state of a header menu shown as a hamburger menu on narrow screens (the CSS decides when the
 * toggle button is visible; on wide screens the menu is always shown as before).
 *
 * The menu closes when:
 * - the page changes (the menu remembers the path it was opened on, so a new path means "closed"),
 * - a link inside the menu is clicked (also when it is the current page),
 * - Esc is pressed (focus returns to the toggle button),
 * - the user presses outside the header.
 */
export function useMenuToggle<T extends HTMLElement>() {
  const { pathname } = useLocation()
  const [openPath, setOpenPath] = useState<string | null>(null)
  const open = openPath === pathname
  const buttonRef = useRef<HTMLButtonElement>(null)
  const containerRef = useRef<T>(null)

  const close = useCallback((returnFocus: boolean) => {
    setOpenPath(null)
    if (returnFocus) buttonRef.current?.focus()
  }, [])

  const toggle = () => setOpenPath(open ? null : pathname)

  // Clicking a link in the menu closes it (navigation to another page closes it anyway).
  const onMenuClick = (e: MouseEvent<HTMLElement>) => {
    if ((e.target as HTMLElement).closest('a')) setOpenPath(null)
  }

  useEffect(() => {
    if (!open) return
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') close(true)
    }
    const onPointerDown = (e: PointerEvent) => {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) close(false)
    }
    document.addEventListener('keydown', onKeyDown)
    document.addEventListener('pointerdown', onPointerDown)
    return () => {
      document.removeEventListener('keydown', onKeyDown)
      document.removeEventListener('pointerdown', onPointerDown)
    }
  }, [open, close])

  return { open, toggle, onMenuClick, buttonRef, containerRef }
}
