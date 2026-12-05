// yarn test
//
// Example proof-of-concept layout: each test starts from a fresh deployLocal() on the in-process Hardhat network,
// and the test accounts act as relayer, validators and executor.
const { deployLocal } = require('../scripts/deploy_local');
const { runDeposit, runWithdrawal, assertBacked } = require('../scripts/flow_local');

describe('Bridge flow', () => {
  it('credits a deposit and pays out a withdrawal with matching backing', async () => {
    const deployment = await deployLocal();
    await runDeposit(deployment);
    await runWithdrawal(deployment);
    await assertBacked(deployment);
  });
});
