import './avatar.css'

// プロフィール画像（1-2）。画像がないときは既定の表示（名前の頭文字）。画像は縮小せず、CSS で丸く切り抜く。
export function Avatar({ url, name, size = 48 }: { url: string | null | undefined; name: string | null | undefined; size?: number }) {
  const style = { width: size, height: size, fontSize: Math.round(size * 0.42) }
  if (url) return <img className="avatar" src={url} alt="" style={style} />
  const initial = (name ?? '').trim().charAt(0) || '?'
  return (
    <span className="avatar avatar-default" style={style} aria-hidden="true">
      {initial}
    </span>
  )
}
