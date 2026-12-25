const { contextBridge, ipcRenderer } = require('electron')

contextBridge.exposeInMainWorld('api', {
  onUsage: (cb) => ipcRenderer.on('usage', (_e, data) => cb(data)),
  onRealUsage: (cb) => ipcRenderer.on('real-usage', (_e, u) => cb(u)),
  onProfile: (cb) => ipcRenderer.on('profile', (_e, p) => cb(p)),
  onError: (cb) => ipcRenderer.on('usage-error', (_e, msg) => cb(msg)),
  onConfig: (cb) => ipcRenderer.on('config', (_e, cfg) => cb(cfg)),
  onAccounts: (cb) => ipcRenderer.on('accounts', (_e, d) => cb(d)),
  onLog: (cb) => ipcRenderer.on('log', (_e, l) => cb(l)),
  onDebugState: (cb) => ipcRenderer.on('debug-state', (_e, o) => cb(o)),
  onAquecimento: (cb) => ipcRenderer.on('aquecimento', (_e, ev) => cb(ev)),
  saveConfig: (patch) => ipcRenderer.send('save-config', patch),
  swapAction: (action, payload) => ipcRenderer.invoke('swap-action', action, payload),
  gitAction: (action, payload) => ipcRenderer.invoke('git-action', action, payload),
  capyAction: (action, payload) => ipcRenderer.invoke('capy-action', action, payload),
  resize: (w, h) => ipcRenderer.send('resize', w, h),
  openUsage: () => ipcRenderer.send('open-usage'),
  openSite: () => ipcRenderer.send('open-site'),
  quit: () => ipcRenderer.send('quit'),
  esconder: () => ipcRenderer.send('esconder'),
})
