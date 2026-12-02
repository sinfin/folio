(() => {
  // NOTE: Intentionally duplicated in app/components/folio/embed/box_component.js.
  // Keep this file self-contained so static embed works with only data/embed/source assets.
  const relativeLuminance = (hex) => {
    try {
      const r = parseInt(hex.slice(1, 3), 16) / 255
      const g = parseInt(hex.slice(3, 5), 16) / 255
      const b = parseInt(hex.slice(5, 7), 16) / 255

      if (isNaN(r) || isNaN(g) || isNaN(b)) {
        return 1
      }

      const rLinear = r <= 0.03928 ? r / 12.92 : Math.pow((r + 0.055) / 1.055, 2.4)
      const gLinear = g <= 0.03928 ? g / 12.92 : Math.pow((g + 0.055) / 1.055, 2.4)
      const bLinear = b <= 0.03928 ? b / 12.92 : Math.pow((b + 0.055) / 1.055, 2.4)

      return 0.2126 * rLinear + 0.7152 * gLinear + 0.0722 * bLinear
    } catch (error) {
      return 1
    }
  }

  const urlParamsForTheme = new URLSearchParams(window.location.search)
  const legacyBackgroundColor = urlParamsForTheme.get('backgroundColor')
  const lightModeBackgroundColor = urlParamsForTheme.get('lightModeBackgroundColor')
  const darkModeBackgroundColor = urlParamsForTheme.get('darkModeBackgroundColor')

  const validateHexColor = (value) => value && /^#[0-9A-Fa-f]{6}$/.test(value)

  // Safari does not propagate the embedder's color-scheme into the iframe's
  // prefers-color-scheme media query, so reading it directly is the reliable source.
  const embedderColorScheme = () => {
    try {
      if (window.parent === window) return null
      const theme = window.parent.document.documentElement.getAttribute('data-bs-theme')
      return (theme === 'light' || theme === 'dark') ? theme : null
    } catch (error) {
      return null
    }
  }

  const applyDocumentBackground = (explicitScheme) => {
    let hex = null
    let useDarkClass = false

    if (validateHexColor(lightModeBackgroundColor) && validateHexColor(darkModeBackgroundColor)) {
      let scheme
      if (explicitScheme === 'light' || explicitScheme === 'dark') {
        scheme = explicitScheme
      } else {
        scheme = embedderColorScheme() ||
          (window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light')
      }
      hex = scheme === 'dark' ? darkModeBackgroundColor : lightModeBackgroundColor
      useDarkClass = relativeLuminance(hex) < 0.5
    } else if (validateHexColor(legacyBackgroundColor)) {
      hex = legacyBackgroundColor
      useDarkClass = relativeLuminance(hex) < 0.5
    }

    if (!hex) return

    document.documentElement.style.backgroundColor = hex
    document.body.style.backgroundColor = hex
    document.body.classList.toggle('f-embed-body--dark-background', useDarkClass)
  }

  // Script runs in <head>; body may not exist yet — defer theme until DOM is ready.
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => {
      applyDocumentBackground()
    })
  } else {
    applyDocumentBackground()
  }

  const setDynamicMinHeight = (iframe) => {
    if (!iframe.src || !iframe.src.includes('facebook.com')) return
    if (iframe.style.minHeight) return

    const heightString = iframe.getAttribute('height')
    if (!heightString) return

    const height = parseInt(heightString, 10)

    if (height) {
      iframe.style.minHeight = `${height + 1}px`
    }
  }

  // Without fillWidth the iframe keeps its attribute width and only shrinks to
  // fit narrower containers; fillWidth also lets it grow to the container.
  const makeEmbeddedIframesResponsive = (container, fillWidth) => {
    container.querySelectorAll('iframe').forEach((iframe) => {
      const width = parseInt(iframe.getAttribute('width'), 10)
      const height = parseInt(iframe.getAttribute('height'), 10)

      if (width > 0 && height > 0) {
        iframe.style.aspectRatio = `${width} / ${height}`
        iframe.style.height = 'auto'
        iframe.style.maxWidth = '100%'

        if (fillWidth) {
          iframe.style.width = '100%'
        }
      }
    })
  }

  const createEmbedElement = (data) => {
    const container = document.createElement('div')
    container.className = 'f-embed__container'

    const urlParams = new URLSearchParams(window.location.search)

    if (urlParams.get('centered') === '1') {
      container.classList.add('f-embed__container--centered')
    }

    const fullWidthIframes = urlParams.get('fullWidthIframes') === '1'

    if (fullWidthIframes) {
      container.classList.add('f-embed__container--full-width-iframes')
    }

    if (data.html) {
      container.innerHTML = data.html
      makeEmbeddedIframesResponsive(container, fullWidthIframes)

      // Extract and execute scripts manually
      const scripts = container.querySelectorAll('script')
      scripts.forEach(script => {
        const newScript = document.createElement('script')
        if (script.src) {
          newScript.src = script.src
          newScript.async = script.async
        } else {
          newScript.textContent = script.textContent
        }
        document.head.appendChild(newScript)
        script.remove() // Remove the old script to avoid duplication
      })

      return container
    }

    if (!data.url || !data.type) {
      container.innerHTML = '<p>Invalid embed data</p>'
      return container
    }

    const type = data.type
    const url = data.url

    switch (type) {
      case 'youtube': {
        let videoId = url.match(/[?&]v=([^&]+)/)?.[1]
        if (!videoId) {
          videoId = url.match(/youtu\.be\/([a-zA-Z0-9\-_]+)/)?.[1]
        }

        const isShorts = !videoId && /\/shorts\//.test(url)
        if (!videoId) {
          videoId = url.match(/\/shorts\/([a-zA-Z0-9\-_]+)/)?.[1]
        }

        if (videoId) {
          const width = isShorts ? 360 : 560
          const height = isShorts ? 640 : 315
          const iframeClass = isShorts ? 'f-embed__youtube-iframe f-embed__youtube-iframe--shorts' : 'f-embed__youtube-iframe'

          container.innerHTML = `
            <iframe
              class="${iframeClass}"
              width="${width}"
              height="${height}"
              src="https://www.youtube.com/embed/${videoId}"
              frameborder="0"
              allowfullscreen>
            </iframe>
          `
          container.classList.add('f-embed__container--youtube')
        }
        break
      }

      case 'instagram': {
        const postId = url.match(/\/p\/([a-zA-Z0-9\-_]+)/)?.[1]
        if (postId) {
          container.innerHTML = `
            <blockquote class="instagram-media f-embed__blockquote--instagram" data-instgrm-permalink="${url}">
              <a target="_blank" href="${url}">View this post on Instagram</a>
            </blockquote>

            <span class="f-embed__loader f-embed__loader--instagram"></span>
          `
          container.classList.add('f-embed__container--instagram')

          loadInstagramScript()
        }
        break
      }

      case 'twitter': {
        const statusMatch = url.match(/\/status\/(\d+)/)
        const statusId = statusMatch?.[1]
        // Normalize x.com URLs to twitter.com for widget compatibility
        const twitterUrl = url.replace(/^https?:\/\/(www\.)?x\.com\//, 'https://twitter.com/')

        if (statusId) {
          container.innerHTML = `
            <blockquote class="twitter-tweet" data-conversation="none" data-dnt="true" data-theme="light">
              <p lang="en" dir="ltr"></p>
              <a target="_blank" href="${twitterUrl}">View this Tweet</a>
            </blockquote>
            <span class="f-embed__loader f-embed__loader--twitter"></span>
          `
          container.classList.add('f-embed__container--twitter')
        }
        loadTwitterScript()
        break
      }

      case 'pinterest': {
        const match = url.match(/\/pin\/(?:[^/]*--)?([0-9]+)/)
        const pinId = match?.[1]
        if (pinId) {
          const canonicalUrl = `https://pinterest.com/pin/${pinId}/`
          container.innerHTML = `
            <a data-pin-do="embedPin" data-pin-width="medium" href="${canonicalUrl}"></a>
          `
          container.classList.add('f-embed__container--pinterest')
          loadPinterestScript()
        }
        break
      }

      default:
        container.innerHTML = `<a href="${url}" target="_blank">View content</a>`
    }

    return container
  }

  const loadInstagramScript = () => {
    if (!window.instgrm && !document.querySelector('script[src*="instagram.com/embed"]')) {
      const script = document.createElement('script')
      script.src = 'https://www.instagram.com/embed.js'
      script.async = true
      script.onload = () => {
        if (window.instgrm && window.instgrm.Embeds) {
          window.instgrm.Embeds.process()
        }
      }
      document.head.appendChild(script)
    } else if (window.instgrm) {
      window.instgrm.Embeds.process()
    }
  }

  let twitterLoading = false

  const loadTwitterScript = () => {
    if (!window.twttr && !document.querySelector('script[src*="twitter.com/widgets"]')) {
      const script = document.createElement('script')
      script.src = 'https://platform.twitter.com/widgets.js'
      script.async = true
      script.onload = () => {
        if (window.twttr && window.twttr.widgets) {
          twitterLoading = true
          window.twttr.widgets.load().then(() => {
            twitterLoading = false
          })
        }
      }
      document.head.appendChild(script)
    } else if (window.twttr && window.twttr.widgets && !twitterLoading) {
      twitterLoading = true
      window.twttr.widgets.load().then(() => {
        twitterLoading = false
      })
    }
  }

  const loadPinterestScript = () => {
    if (!window.PinUtils && !document.querySelector('script[src*="pinterest.com/js/pinit"]')) {
      const script = document.createElement('script')
      script.src = 'https://assets.pinterest.com/js/pinit.js'
      script.async = true
      script.onload = () => {
        if (window.PinUtils) {
          window.PinUtils.build()
        }
      }
      document.head.appendChild(script)
    } else if (window.PinUtils) {
      window.PinUtils.build()
    }
  }

  const postResizeMessage = (width, height) => {
    window.parent.postMessage({
      type: 'f-embed:resized',
      width,
      height
    }, window.origin)
  }

  const setupResizeObserver = (element) => {
    if (typeof window.ResizeObserver === 'undefined') return

    const resizeObserver = new window.ResizeObserver(entries => {
      for (const entry of entries) {
        const { width, height } = entry.contentRect
        postResizeMessage(width, height)
      }
    })

    resizeObserver.observe(element)

    // Send initial size
    const rect = element.getBoundingClientRect()
    postResizeMessage(rect.width, rect.height)
  }

  const setData = (data) => {
    if (!data || !data.active) {
      document.body.innerHTML = ''
      return
    }

    const embedElement = createEmbedElement(data)

    const iframe = embedElement.querySelector('iframe')
    if (iframe) {
      setDynamicMinHeight(iframe)
    }

    document.body.innerHTML = ''
    document.body.appendChild(embedElement)
    setupResizeObserver(embedElement)

    window.parent.postMessage({ type: 'f-embed:rendered-embed' }, window.origin)
  }

  window.addEventListener('message', (e) => {
    if (e.origin !== window.origin) return
    if (!e.data) return

    switch (e.data.type) {
      case 'f-embed:set-data':
        setData(e.data.folioEmbedData)
        break
      case 'f-embed:set-color-scheme': {
        const scheme = e.data.colorScheme
        if (scheme === 'light' || scheme === 'dark') {
          applyDocumentBackground(scheme)
        }
        break
      }
    }
  })

  window.parent.postMessage({ type: 'f-embed:javascript-evaluated' }, window.origin)
})()
