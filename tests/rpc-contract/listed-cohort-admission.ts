import assert from 'node:assert/strict';
import type {Address, Instruction} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import {registerTestMarginForActivation} from './account-membership-setup.js';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {appendCoverage} from './coverage-provisioning.js';
import type {ExpectedInstructionError} from './instruction-errors.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';

type Setup = Awaited<ReturnType<typeof liquidityExecutionSetup>>;

export async function qualifyListedCohort(h: CanonicalHarness, setup: Setup, rpc: Pick<sdk.UserRpc,'call'>,
  flush: () => Promise<void>, lanes: Map<Address,Address>, emptyMember: Address, checked: Instruction, legacy: Instruction) {
  const {venue, traderOwner: owner, common} = setup;
  const [portfolio] = await sdk.deriveAccountPortfolio(venue, owner.address, 0);
  const [candidate] = await sdk.deriveMarginAccount(portfolio, 2);
  const registry = async () => sdk.getVenueRegistryDecoder().decode((await h.read(common.registry))!);
  const baseline = await registry();
  assert.deepEqual([baseline.financialCount, baseline.registeredCount], [12n,12n]);
  const join = await registerTestMarginForActivation(h, common, setup.payer, {
    owner, portfolio, margin: candidate, subaccountIndex: 2, mode: 1, isolatedMarketIndex: 0, role: 0,
  });
  assert.equal((await registry()).financialCount, baseline.financialCount);
  await h.send('cohort activates thirteenth member before opening', [join], [owner]);
  const over = await registry();
  assert.deepEqual([over.financialCount, over.registeredCount], [13n,13n]);

  async function transition(margin: Address, activate: boolean) {
    await flush();
    const state = await sdk.readMarginMembership(rpc, venue, owner.address, margin, true, setup.identity.marginLayout);
    assert.equal(state.storageState?.readyCapacity,13n);
    const input = {...common,...state,owner};
    const ix = activate ? sdk.getActivateMarginInstruction(input) : sdk.getDeactivateMarginInstruction(input);
    const full = {...ix, accounts:[...ix.accounts,...state.remaining]};
    return activate ? full : appendCoverage(full,[lanes.get(margin)!]);
  }
  async function refuse(label: string, ix: Instruction, error: ExpectedInstructionError, signedByOwner = false) {
    const ignored = [owner.address,setup.payer.address]; // Fee payer lamports can move even on rejection.
    const watched = [...new Set([...(checked.accounts ?? []).filter(meta=>(meta.role & 1)!==0).map(meta=>meta.address),
      ...(ix.accounts ?? []).filter(meta=>(meta.role & 1)!==0).map(meta=>meta.address),
      common.registry, portfolio, candidate, emptyMember, setup.vault])].filter(key=>!ignored.includes(key));
    const image = () => Promise.all(watched.map(key=>h.read(key)));
    const before = await image();
    await h.send(label,[ix],signedByOwner ? [owner] : [],error);
    assert.deepEqual(await image(),before,label);
  }
  await refuse('cohort refuses unchecked legacy opening',legacy,sdk.CLEARING_ERROR__PROFILE);
  await refuse('cohort refuses thirteen financial roots',checked,sdk.CLEARING_ERROR__CAPACITY);
  await h.send('cohort deactivates empty thirteenth member',[await transition(candidate,false)],[owner]);
  const admitted = await registry();
  assert.deepEqual([admitted.financialCount,admitted.registeredCount],[12n,13n]);
  await refuse('cohort refuses BTC market as financial membership',
    {...checked,accounts:checked.accounts!.map(meta=>meta.address===common.registry
      ? {...meta,address:setup.markets[0]} : meta)},'InvalidAccountData');
  await h.send('open funded wider venue for qualification',[checked]);
  assert.deepEqual(await registry(),admitted);
  await refuse('cohort refuses financial join after opening',await transition(candidate,true),sdk.CLEARING_ERROR__PROFILE,true);
  await refuse('cohort refuses financial exit after opening',await transition(emptyMember,false),sdk.CLEARING_ERROR__PROFILE,true);
  return {candidate, registered:admitted.registeredCount, financialBefore:over.financialCount, financialAtOpening:admitted.financialCount};
}
