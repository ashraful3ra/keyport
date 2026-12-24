// Colors plain server output: errors, warnings, success words, IPs, URLs,
// dates, UUIDs, MAC addresses. Rules:
//  - Only text printed with the default color is touched. If the program
//    already set a color (ls --color, a colored prompt, git) it is left alone.
//  - Nothing happens in the alternate screen (vim, htop, less, mc, nano).
//  - Only SGR color codes are added, so character widths and cursor
//    positions never change.

const ESC = '\x1b'
const FG_RESET = '\x1b[39m'

interface Rule {
  re: RegExp
  sgr: string
  reset?: string
}

// Word match that skips file names and paths like error.log or /var/log/failed
const word = (words: string[]) => new RegExp(`(?<![\\w./-])(?:${words.join('|')})(?![\\w/-]|\\.\\w)`, 'gi')

// Order matters: earlier rules win when matches overlap.
const RULES: Rule[] = [
  // URLs
  { re: /\b(?:https?|ftp|ssh|wss?):\/\/[^\s"'<>`]+[^\s"'<>`.,;:!?)\]]/g, sgr: '\x1b[38;2;106;168;255;4m', reset: '\x1b[24;39m' },
  // UUID
  { re: /\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi, sgr: '\x1b[38;2;143;155;179m' },
  // ISO date / datetime, syslog dates
  {
    re: /\b\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2}(?:[.,]\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?\b|\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2}\s+\d{2}:\d{2}:\d{2}\b/g,
    sgr: '\x1b[38;2;194;155;255m'
  },
  // MAC address
  { re: /\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b/gi, sgr: '\x1b[38;2;245;199;118m' },
  // time hh:mm:ss
  { re: /\b\d{2}:\d{2}:\d{2}(?:[.,]\d+)?\b/g, sgr: '\x1b[38;2;194;155;255m' },
  // IPv4 with optional CIDR / port
  {
    re: /\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\/\d{1,2}|:\d{1,5})?\b/g,
    sgr: '\x1b[38;2;62;227;200m'
  },
  // IPv6 (full or compressed with at least two groups)
  {
    re: /(?<![\w:.])(?=[0-9a-f:]*::|(?:[0-9a-f]{1,4}:){7})(?:[0-9a-f]{0,4}:){2,7}[0-9a-f]{1,4}(?:\/\d{1,3})?(?![\w:])/gi,
    sgr: '\x1b[38;2;62;227;200m'
  },
  // bad
  {
    re: word(['error', 'errors', 'err', 'fail', 'failed', 'failure', 'fatal', 'critical', 'crit', 'panic', 'emerg', 'alert', 'denied', 'refused', 'unreachable', 'timeout', 'timed out', 'invalid', 'exception', 'traceback', 'segfault', 'killed', 'not found', 'no such file or directory', 'permission denied', 'inactive', 'dead', 'down', 'disabled', 'offline', 'stopped', 'corrupt']),
    sgr: '\x1b[1;38;2;247;118;142m',
    reset: '\x1b[22;39m'
  },
  // warning
  { re: word(['warn', 'warning', 'warnings', 'deprecated', 'notice', 'caution', 'retry', 'retrying', 'pending', 'degraded', 'skipped', 'skip']), sgr: '\x1b[38;2;245;199;118m' },
  // good
  {
    re: word(['ok', 'okay', 'success', 'successful', 'successfully', 'succeeded', 'done', 'passed', 'pass', 'completed', 'complete', 'active', 'running', 'enabled', 'online', 'up', 'healthy', 'ready', 'started', 'listening', 'established', 'connected', 'accepted', 'installed', 'true', 'yes']),
    sgr: '\x1b[38;2;94;230;168m'
  },
  // info / debug levels
  { re: word(['info', 'debug', 'trace', 'verbose']), sgr: '\x1b[38;2;106;168;255m' },
  // HTTP methods
  { re: /\b(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)\b/g, sgr: '\x1b[38;2;214;184;255m' },
  // quoted strings
  { re: /"[^"\n\r\x1b]{1,200}"|'[^'\n\r\x1b]{1,200}'/g, sgr: '\x1b[38;2;255;217;143m' }
]

function colorize(text: string): string {
  if (text.length < 2 || !/[0-9A-Za-z"']/.test(text)) return text
  // Collect non-overlapping matches, first rule wins.
  const marks: { start: number; end: number; rule: Rule }[] = []
  for (const rule of RULES) {
    rule.re.lastIndex = 0
    let m: RegExpExecArray | null
    while ((m = rule.re.exec(text))) {
      if (!m[0]) {
        rule.re.lastIndex++
        continue
      }
      const start = m.index
      const end = start + m[0].length
      if (!marks.some((k) => start < k.end && end > k.start)) marks.push({ start, end, rule })
    }
  }
  if (!marks.length) return text
  marks.sort((a, b) => a.start - b.start)
  let out = ''
  let pos = 0
  for (const k of marks) {
    out += text.slice(pos, k.start) + k.rule.sgr + text.slice(k.start, k.end) + (k.rule.reset ?? FG_RESET)
    pos = k.end
  }
  return out + text.slice(pos)
}

/** One per terminal: it tracks color state and the alternate screen across chunks. */
export class OutputHighlighter {
  private carry = ''
  /** True when the program has set a foreground/background color. */
  private colored = false
  private alt = false

  process(chunk: string): string {
    let data = this.carry + chunk
    this.carry = ''

    // Keep an unfinished escape sequence for the next chunk.
    const lastEsc = data.lastIndexOf(ESC)
    if (lastEsc !== -1 && lastEsc > data.length - 32) {
      const tail = data.slice(lastEsc)
      if (!isCompleteEscape(tail)) {
        this.carry = tail
        data = data.slice(0, lastEsc)
      }
    }

    let out = ''
    let text = ''
    let i = 0
    const flush = () => {
      if (text) {
        out += this.alt || this.colored ? text : colorize(text)
        text = ''
      }
    }

    while (i < data.length) {
      if (data[i] !== ESC) {
        text += data[i++]
        continue
      }
      flush()
      const seq = readEscape(data, i)
      this.track(seq)
      out += seq
      i += seq.length
    }
    flush()
    return out
  }

  reset(): void {
    this.carry = ''
    this.colored = false
    this.alt = false
  }

  private track(seq: string): void {
    // Alternate screen on/off
    const mode = seq.match(/^\x1b\[\?(1049|1047|47)([hl])$/)
    if (mode) {
      this.alt = mode[2] === 'h'
      return
    }
    // SGR
    const sgr = seq.match(/^\x1b\[([\d;:]*)m$/)
    if (!sgr) return
    const params = sgr[1] === '' ? [0] : sgr[1].split(/[;:]/).map(Number)
    for (let p = 0; p < params.length; p++) {
      const n = params[p]
      if (n === 0) this.colored = false
      else if (n === 39 || n === 49) {
        // default fg/bg: colored only if the other is still set (approximation)
        this.colored = false
      } else if ((n >= 30 && n <= 37) || (n >= 40 && n <= 47) || (n >= 90 && n <= 97) || (n >= 100 && n <= 107) || n === 7) {
        this.colored = true
      } else if (n === 38 || n === 48) {
        this.colored = true
        p += params[p + 1] === 5 ? 2 : params[p + 1] === 2 ? 4 : 0
      }
    }
  }
}

function isCompleteEscape(s: string): boolean {
  return readEscape(s, 0).length < s.length || /^\x1b(?:\[[\x30-\x3f]*[\x20-\x2f]*[\x40-\x7e]|\][^\x07]*(?:\x07|\x1b\\)|[^[\]P^_X])$/.test(s)
}

/** Returns the full escape sequence starting at data[i] (or as much as exists). */
function readEscape(data: string, i: number): string {
  const next = data[i + 1]
  if (next === undefined) return data.slice(i)
  if (next === '[') {
    // CSI: params 0x30-0x3f, intermediates 0x20-0x2f, final 0x40-0x7e
    let j = i + 2
    while (j < data.length && data.charCodeAt(j) >= 0x20 && data.charCodeAt(j) <= 0x3f) j++
    if (j < data.length && data.charCodeAt(j) >= 0x40 && data.charCodeAt(j) <= 0x7e) j++
    return data.slice(i, j)
  }
  if (next === ']' || next === 'P' || next === '_' || next === '^' || next === 'X') {
    // OSC / DCS / APC ...: until BEL or ST
    let j = i + 2
    while (j < data.length) {
      if (data[j] === '\x07') return data.slice(i, j + 1)
      if (data[j] === ESC && data[j + 1] === '\\') return data.slice(i, j + 2)
      j++
    }
    return data.slice(i)
  }
  // charset selection like ESC ( B takes one more byte
  if ('()*+-./#%'.includes(next)) return data.slice(i, i + 3)
  return data.slice(i, i + 2)
}
