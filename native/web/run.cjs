// Runs an exported web game in headless Chromium and prints what the game prints.
//   node run.cjs FOLDER SECONDS [ARGUMENT...]
// The arguments go to the game, like on a command line. Ends when the game quits, with its exit code.
// Ends with 2 when the page fails, or when the game has not quit after SECONDS.
// Needs Playwright with its Chromium.
const { chromium } = require('playwright')
const fs = require('fs')
const http = require('http')
const path = require('path')

const [folder, seconds, ...args] = process.argv.slice(2)
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' }

// Quitting does not close the page, but Godot calls onExit. The sound driver is off: nobody listens,
// and it throws when the game quits before it has started. The limit is for the stack of a crash.
const config = `Error.stackTraceLimit = 20
GODOT_CONFIG.args = ${JSON.stringify(['--audio-driver', 'Dummy', ...args])}
GODOT_CONFIG.onExit = code => gameQuit(code)
`

const server = http.createServer((request, response) => {
	const name = request.url === '/' ? 'index.html' : path.basename(request.url)
	const file = path.join(folder, name)
	if (!fs.existsSync(file)) return response.writeHead(404).end()
	response.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream' })
	if (name !== 'index.html') return fs.createReadStream(file).pipe(response)
	response.end(fs.readFileSync(file, 'utf8').replace('const engine =', () => config + 'const engine ='))
})

async function run() {
	await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
	// Godot needs WebGL 2, here without a graphics card.
	const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] })
	const page = await browser.newPage()
	// The exit code, or a text that says what went wrong.
	const end = await new Promise(resolve => {
		setTimeout(resolve, seconds * 1000, `The game did not quit within ${seconds} seconds`)
		page.on('console', message => {
			// Chromium's own remarks about drawing.
			if (!message.text().includes('GL Driver Message')) console.log(message.text())
		})
		page.on('pageerror', error => resolve(`The page failed: ${error.stack || error}`))
		page.on('crash', () => resolve('The page crashed, maybe out of memory'))
		// Godot's page shows here why the game did not start. That includes a crash before the first frame.
		page.waitForSelector('#status-notice:not(:empty)', { timeout: 0 })
			.then(async notice => resolve(`The game did not start, or crashed: ${await notice.innerText()}`))
			.catch(() => {}) // The game started, and the notice is gone.
		page.exposeFunction('gameQuit', resolve)
			.then(() => page.goto(`http://127.0.0.1:${server.address().port}/`))
			.catch(error => resolve(`The page did not open: ${error.message}`))
	})
	await browser.close()
	if (typeof end === 'string') console.log(end)
	process.exit(typeof end === 'string' ? 2 : end)
}

run().catch(error => { console.log(error.stack); process.exit(2) })
