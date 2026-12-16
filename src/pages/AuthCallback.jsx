import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'

// Supabase redirects here after the SSO (SAML) sign-in. The SDK handles the token
// exchange automatically; we just wait for the session and redirect.
export default function AuthCallback() {
  const navigate = useNavigate()

  useEffect(() => {
    const { data: { subscription } } = supabase.auth.onAuthStateChange((event, session) => {
      if (event === 'SIGNED_IN' && session) {
        let dest = '/'
        try {
          const saved = sessionStorage.getItem('postLoginPath')
          sessionStorage.removeItem('postLoginPath')
          if (saved && saved.startsWith('/') && !saved.startsWith('//')) dest = saved
        } catch { /* storage unavailable */ }
        navigate(dest, { replace: true })
      }
    })
    return () => subscription.unsubscribe()
  }, [navigate])

  return (
    <div className="min-h-screen flex items-center justify-center text-gray-400">
      Signing you in…
    </div>
  )
}
