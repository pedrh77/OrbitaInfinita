const { harness } = require('../../scripts/test-game.cjs');

const planet = {
  x: 214, y: 490, r: 34, target: true,
  orbitMotion: { cx: 190, cy: 490, radius: 24, angle: 0, speed: 0.55 }
};
const cases = [-1, 1].map(direction => {
  const legacy = harness();
  legacy.game.fixture({
    ship: { mode: 'orbit', x: 180, y: 700 },
    planets: [planet],
    phenomena: [
      { type: 'nebula', x: 180, y: 600, r: 250 },
      { type: 'solarWind', x: 220, y: 600, r: 250, direction },
      { type: 'gravityRift', x: 150, y: 600, r: 250, direction },
      { type: 'boostGate', x: 180, y: 650, r: 17 }
    ]
  });
  const state = legacy.snapshot();
  const result = legacy.game.tracePrediction();
  const samples = [];
  for (let step = 1; step <= result.count; step++) {
    if (step % 12 !== 0 && step !== result.count) continue;
    samples.push([step, result.points[2 * (step - 1)], result.points[2 * (step - 1) + 1]]);
  }
  return {
    ship: state.ship, charge: state.charge, planets: state.planets, phenomena: state.phenomena,
    outcome: result.outcome, steps: result.count, samples
  };
});
console.log(JSON.stringify(cases, null, 2));
