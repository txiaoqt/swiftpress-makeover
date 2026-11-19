// Existing local Chrome + Node's built-in DevTools WebSocket; no browser dependency.
import { spawn } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { root } from './unified-order-fixtures.mjs'

const directory = resolve(root, 'node_modules/.cache/unified-order-continuation/visual')
const port = 19473
const browser = spawn('C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe', ['--headless', '--disable-gpu', '--no-sandbox', '--no-first-run', '--disable-background-networking', '--disable-extensions', '--hide-scrollbars', `--remote-debugging-port=${port}`, '--remote-debugging-address=127.0.0.1', `--user-data-dir=${resolve(directory, 'cdp-profile')}`, 'about:blank'], { stdio: 'ignore', windowsHide: true })
let socket
try {
  let targets
  for (let attempt = 0; attempt < 30; attempt++) {
    try { targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (targets.some(target => target.type === 'page')) break } catch {}
    await new Promise(resolve => setTimeout(resolve, 250))
  }
  const target = targets?.find(target => target.type === 'page')
  if (!target) throw new Error('Local Chrome DevTools did not start')
  socket = new WebSocket(target.webSocketDebuggerUrl)
  await new Promise((resolve, reject) => { socket.addEventListener('open', resolve, { once: true }); socket.addEventListener('error', reject, { once: true }) })
  let sequence = 0
  const pending = new Map()
  socket.addEventListener('message', event => {
    const message = JSON.parse(String(event.data))
    const task = pending.get(message.id)
    if (task) {
      pending.delete(message.id)
      if (message.error) task.reject(new Error(JSON.stringify(message.error)))
      else task.resolve(message.result)
    }
  })
  function command(method, params = {}) {
    return new Promise((resolve, reject) => {
      const id = ++sequence
      pending.set(id, { resolve, reject })
      socket.send(JSON.stringify({ id, method, params }))
    })
  }
  await command('Page.enable')
  const results = []
  for (const [name, page, width, height] of [
    ['registered-1440', 'registered-pending', 1440, 1973], ['registered-390', 'registered-pending', 390, 2401],
    ['guest-1440', 'guest-ready', 1440, 2154], ['guest-390', 'guest-ready', 390, 2401],
    ['manual-1440', 'manual-ready', 1440, 1945], ['manual-390', 'manual-ready', 390, 2401],
  ]) {
    await command('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false })
    await command('Page.navigate', { url: pathToFileURL(resolve(directory, `${page}.html`)).href })
    for (let attempt = 0; attempt < 40; attempt++) {
      const state = await command('Runtime.evaluate', { expression: 'document.readyState', returnByValue: true })
      if (state.result.value === 'complete') break
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    const measured = await command('Runtime.evaluate', { expression: 'JSON.stringify({viewport:innerWidth,scrollWidth:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,duplicateIds:[...document.querySelectorAll("[id]")].map(el=>el.id).filter((id,index,all)=>all.indexOf(id)!==index)})', returnByValue: true })
    const metrics = JSON.parse(measured.result.value)
    const keyboardFocus = []
    for (let tab = 0; tab < 3; tab++) {
      await command('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9 })
      await command('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9 })
      const focused = await command('Runtime.evaluate', { expression: 'document.activeElement?.getAttribute("aria-label")||document.activeElement?.textContent?.trim().slice(0,70)||document.activeElement?.tagName', returnByValue: true })
      keyboardFocus.push(focused.result.value)
    }
    await command('Runtime.evaluate', { expression: 'document.activeElement?.blur();window.scrollTo(0,0)' })
    const png = await command('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y: 0, width, height: Math.max(height, metrics.height), scale: 1 } })
    writeFileSync(resolve(directory, `${name}.png`), Buffer.from(png.data, 'base64'))
    results.push({ name, ...metrics, horizontalOverflow: metrics.scrollWidth > width, keyboardFocus })
  }
  writeFileSync(resolve(directory, 'viewport-results.json'), JSON.stringify(results, null, 2))
  console.log(JSON.stringify(results))
  await command('Browser.close')
} finally {
  socket?.close()
  if (browser.exitCode === null) browser.kill()
}
