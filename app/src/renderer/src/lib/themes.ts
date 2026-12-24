import type { ITheme } from '@xterm/xterm'

export interface TerminalTheme {
  id: string
  name: string
  theme: ITheme
}

export const TERMINAL_THEMES: TerminalTheme[] = [
  {
    id: 'keyport',
    name: 'KeyPort Night',
    theme: {
      background: '#0d1119',
      foreground: '#d8dee9',
      cursor: '#3ee3c8',
      cursorAccent: '#0d1119',
      selectionBackground: '#3ee3c844',
      black: '#1b2130',
      red: '#f7768e',
      green: '#5ee6a8',
      yellow: '#f5c776',
      blue: '#6aa8ff',
      magenta: '#c29bff',
      cyan: '#3ee3c8',
      white: '#c7cfdc',
      brightBlack: '#4a5670',
      brightRed: '#ff8fa3',
      brightGreen: '#7ff2bd',
      brightYellow: '#ffd98f',
      brightBlue: '#8fbfff',
      brightMagenta: '#d6b8ff',
      brightCyan: '#7ef0dc',
      brightWhite: '#f2f5fa'
    }
  },
  {
    id: 'midnight',
    name: 'Midnight Blue',
    theme: {
      background: '#0b1020',
      foreground: '#cdd6f4',
      cursor: '#89b4fa',
      selectionBackground: '#89b4fa40',
      black: '#1e2233',
      red: '#f38ba8',
      green: '#a6e3a1',
      yellow: '#f9e2af',
      blue: '#89b4fa',
      magenta: '#cba6f7',
      cyan: '#94e2d5',
      white: '#bac2de',
      brightBlack: '#585b70',
      brightRed: '#f38ba8',
      brightGreen: '#a6e3a1',
      brightYellow: '#f9e2af',
      brightBlue: '#89b4fa',
      brightMagenta: '#cba6f7',
      brightCyan: '#94e2d5',
      brightWhite: '#f5f7ff'
    }
  },
  {
    id: 'ember',
    name: 'Ember',
    theme: {
      background: '#14100e',
      foreground: '#e8dccf',
      cursor: '#ff9e64',
      selectionBackground: '#ff9e6440',
      black: '#2a221d',
      red: '#ea6962',
      green: '#a9b665',
      yellow: '#d8a657',
      blue: '#7daea3',
      magenta: '#d3869b',
      cyan: '#89b482',
      white: '#d4be98',
      brightBlack: '#5a4b40',
      brightRed: '#f28b82',
      brightGreen: '#c0cf7e',
      brightYellow: '#f0c070',
      brightBlue: '#97c7bc',
      brightMagenta: '#e5a3b6',
      brightCyan: '#a3cf9b',
      brightWhite: '#f5ead9'
    }
  },
  {
    id: 'daylight',
    name: 'Daylight',
    theme: {
      background: '#f7f8fb',
      foreground: '#2a3140',
      cursor: '#0ea592',
      cursorAccent: '#f7f8fb',
      selectionBackground: '#0ea59233',
      black: '#2a3140',
      red: '#d1495b',
      green: '#2f9e60',
      yellow: '#b7791f',
      blue: '#3069d6',
      magenta: '#8e4ec6',
      cyan: '#0b8274',
      white: '#c4cad6',
      brightBlack: '#6b7489',
      brightRed: '#e05a6c',
      brightGreen: '#38b06d',
      brightYellow: '#c98a2b',
      brightBlue: '#4a80e8',
      brightMagenta: '#a066d6',
      brightCyan: '#0ea592',
      brightWhite: '#ffffff'
    }
  }
]

export function themeById(id: string): TerminalTheme {
  return TERMINAL_THEMES.find((t) => t.id === id) ?? TERMINAL_THEMES[0]
}
