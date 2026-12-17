import { describe, expect, test } from 'bun:test';

const composePath = 'docker-compose.local.yaml';

describe('local Docker stack', () => {
	test('pins both public images by immutable digest', async () => {
		const compose = await Bun.file(composePath).text();

		expect(compose).toContain(
			'fnsys/dockhand:v1.0.61@sha256:c6ea8aaa6e07625af5eedc4ccabd69527ae7e76e13c6afe25e38c4819cd96f80'
		);
		expect(compose).toContain(
			'pgvector/pgvector:pg16@sha256:e6d8e5e37ceb25639628e11ca011b90ff6f2b7beb9c2698b2575f3b0038a4c30'
		);
		expect(compose).not.toMatch(/^\s*image:\s*.*(?:latest|pg16)\s*$/m);
	});

	test('initializes pgvector before starting Dockhand', async () => {
		const compose = await Bun.file(composePath).text();

		expect(compose).toContain('CREATE EXTENSION IF NOT EXISTS vector');
		expect(compose).toContain("('[1,2]'::vector <-> '[1,2]'::vector)");
		const dockhand = compose.slice(compose.indexOf('  dockhand:'));
		expect(dockhand).toMatch(
			/pgvector-init:\r?\n\s+condition: service_completed_successfully/
		);
	});

	test('keeps host access local and exposes the Docker socket', async () => {
		const compose = await Bun.file(composePath).text();

		expect(compose).toContain('127.0.0.1:5432:5432');
		expect(compose).toContain('127.0.0.1:4131:3000');
		expect(compose).toContain('/var/run/docker.sock:/var/run/docker.sock');
	});
});
