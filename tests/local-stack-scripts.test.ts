import { describe, expect, test } from 'bun:test';

describe('local stack scripts', () => {
	test('E2E verifies the database, pgvector, app health, and Docker socket', async () => {
		const script = Bun.file('scripts/local-stack-e2e.sh');
		expect(await script.exists()).toBe(true);
		const source = await script.text();

		expect(source).toContain('pg_extension');
		expect(source).toContain('::vector <->');
		expect(source).toContain('[ "$distance" = "0" ]');
		expect(source).toContain('/api/health/database');
		expect(source).toContain('docker info --format');
		expect(source).toContain('pendingMigrations');
	});

	test('up rejects unknown arguments and runs the E2E verifier', async () => {
		const source = await Bun.file('scripts/local-stack-up.sh').text();

		expect(source).toContain('Usage: scripts/local-stack-up.sh [--pull]');
		expect(source).toContain('Unknown argument');
		expect(source).toContain('local-stack-e2e.sh');
		expect(source).toContain('docker compose -f "$COMPOSE_FILE" up -d --wait');
	});

	test('down rejects unknown arguments', async () => {
		const source = await Bun.file('scripts/local-stack-down.sh').text();

		expect(source).toContain('Usage: scripts/local-stack-down.sh [--volumes]');
		expect(source).toContain('Unknown argument');
	});
});
