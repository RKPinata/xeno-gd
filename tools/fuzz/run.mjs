// Runs programs (see generate.py) on alien-signals and records what they do.
// Keep in step with run.gd: both must write the same trace.
//   node run.mjs LIBRARY PROGRAMS TRACES
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const [library, input, output] = process.argv.slice(2);
const FUEL = 60; // Actions per step, since programs may well loop forever.
const RECURSED_CHECK = 4;

async function trace(program, index) {
	const lib = await import(`${pathToFileURL(library)}?${index}`); // Fresh global state.
	const log = [];
	const handles = [];
	let effects = 0;
	let fuel = 0;

	const refs = Array.from({ length: program.refs }, () => lib.signal(0));
	const computeds = program.computeds.map((c, i) => lib.computed((previous) => {
		const sum = [c.previous ? previous ?? 0 : 0];
		log.push(`<c${i}`);
		run(c.body, sum);
		log.push(`c${i}:${sum[0]}`);
		return sum[0] % c.modulo;
	}));

	function run(body, sum) {
		for (const action of body) act(action, sum);
	}

	function act([kind, a, b, c], sum) {
		if (--fuel < 0) return;
		switch (kind) {
			case 'read': sum[0] += refs[a](); break;
			case 'computed': sum[0] += computeds[a]() ?? 0; break;
			case 'if': run(refs[a]() % 2 ? b : c, sum); break;
			case 'write': refs[a]((sum[0] + b) % 7); break;
			case 'effect': handles.push(createEffect(a, b)); break;
			case 'scope': handles.push(lib.effectScope(() => run(a, sum))); break;
			case 'batch':
				lib.startBatch();
				try { run(a, sum); } finally { lib.endBatch(); }
				break;
			case 'untracked': {
				const previous = lib.setActiveSub(undefined);
				try { run(a, sum); } finally { lib.setActiveSub(previous); }
				break;
			}
			case 'trigger': lib.trigger(() => a.forEach((i) => refs[i]())); break;
			case 'recurse': {
				const sub = lib.getActiveSub();
				if (sub) sub.flags &= ~RECURSED_CHECK;
				break;
			}
			case 'stop':
				if (handles.length) {
					log.push(`stop${a % handles.length}`);
					handles[a % handles.length]();
				}
				break;
			default: throw new Error(`unknown action ${kind}`);
		}
	}

	function createEffect(body, cleanup) {
		const id = effects++;
		return lib.effect(() => {
			const sum = [0];
			log.push(`<e${id}`);
			run(body, sum);
			log.push(`e${id}:${sum[0]}`);
			if (cleanup) {
				return () => {
					log.push(`x${id}`);
					run(cleanup, [sum[0]]);
				};
			}
		});
	}

	try {
		for (const step of program.steps) {
			fuel = FUEL;
			const sum = [0];
			act(step, sum);
			log.push(`=${sum[0]} |`);
		}
		fuel = FUEL;
		computeds.forEach((c, i) => log.push(`C${i}=${c() ?? 0}`));
		refs.forEach((r, i) => log.push(`R${i}=${r()}`));
	} catch (error) {
		return { crash: String(error) };
	}
	return { log: log.join(' ') };
}

const traces = [];
for (const program of JSON.parse(readFileSync(input))) traces.push(await trace(program, traces.length));
writeFileSync(output, JSON.stringify(traces));
