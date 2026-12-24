describe('Round start', function() {
    integration(function(contextRef) {
        it('emits onBeginRound once at the start of every round, before its action phase', async function () {
            await contextRef.setupTestAsync({
                phase: 'action'
            });

            const { context } = contextRef;

            const starts = [];
            context.game.on('onBeginRound', () => starts.push({ round: context.game.roundNumber, phase: context.game.currentPhase }));

            const firstRound = context.game.roundNumber;
            context.moveToNextActionPhase();
            context.moveToNextActionPhase();

            expect(starts.map((start) => start.round)).toEqual([firstRound + 1, firstRound + 2]);
            expect(starts.every((start) => start.phase !== 'action')).toBe(true);
            expect(context.game.currentPhase).toBe('action');
        });
    });
});
