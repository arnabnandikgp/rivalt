import Lean
import ProgramProofs

open Lean
run_cmd do
  let env ← getEnv
  let mut count : Nat := 0
  for (name, info) in env.constants do
    let some idx := env.getModuleIdxFor? name | continue
    let mod := env.header.moduleNames[idx.toNat]!
    unless [`OwnerDelegate, `OwnerProof, `OwnerBytes, `OwnerScan, `OwnerFresh, `OwnerIndex, `OwnerContext,
            `OwnerEntry, `OwnerImage, `OwnerScratch, `Output, `OwnerOutput,
            `AccountImage, `Address, `OwnerAdmission, `OwnerErrors, `OwnerEvents, `OwnerReceipt, `OwnerProfile,
            `OwnerRead, `OwnerMargin, `OwnerPair, `StoreImage, `OwnerRetire, `OwnerClock, `OwnerGrant,
            `OwnerPairSpec, `OwnerRoutes, `OwnerPosition, `OwnerDual, `OwnerClose,
            `OwnerThree, `OwnerTriple, `OwnerCloseSpec,
            `EventBuffer, `OwnerEmit, `OwnerPay, `OwnerFlow, `OwnerMove, `OwnerSend,
            `Owner, `Govern, `GovernProof, `GovernCopy,
            `GovernRevision, `GovernRole,
            `GovernRoute, `GovernInput, `GovernCheck, `GovernLookup, `GovernRoot, `GovernMarket,
            `GovernGate, `GovernEdit, `GovernFive, `GovernAccess, `GovernRenew,
            `GovernRisk, `GovernWords, `GovernWrites, `GovernReport, `GovernEmit, `GovernCommit,
            `Create, `CreateRent, `Register, `RegisterProof, `RegisterFlat,
            `Observe, `ObserveProof, `ObserveRetain, `Activate, `ActivateProof,
            `Wide, `WideProof, `Fund, `Collect, `CollectProof, `Cash, `CashProof,
            `Tick, `TickProof, `Release].contains mod do continue
    if info.isTheorem || info.isAxiom then
      count := count + 1
      for ax in ← collectAxioms name do
        unless [``propext,``Classical.choice,``Quot.sound].contains ax do
          throwError "{name} depends on {ax}"
  for n in [``Program.OwnerProof.moveStep,``Program.OwnerProof.moveReadback,
      ``Program.OwnerProof.bumpStep,``Program.OwnerProof.nextReadback,
      ``Program.OwnerProof.checkLeg,``Program.OwnerProof.correctLeg,
      ``Program.OwnerProof.clearLegOutcome,``Program.OwnerProof.clearMarginOutcome,
      ``Program.OwnerDelegate.revoke,``Program.OwnerDelegate.issue,``Program.OwnerDelegate.saveStep,
      ``Program.OwnerBytes.delegateStep,``Program.OwnerBytes.delegateReadback,
      ``Program.OwnerBytes.shiftStep,``Program.OwnerBytes.shiftReadback,
      ``Program.OwnerScan.attachEq,``Program.OwnerScan.scanAll,``Program.OwnerScan.rejectDuplicate,
      ``Program.OwnerFresh.newSlot,``Program.OwnerFresh.layout,``Program.OwnerFresh.insertion,
      ``Program.OwnerIndex.fromHeaders,``Program.OwnerIndex.committed,``Program.OwnerIndex.refused,
      ``Program.OwnerIndex.checked,``Program.OwnerIndex.agreement,
      ``Program.OwnerContext.contextCheck,``Program.OwnerContext.authorize,``Program.OwnerContext.refuseContext,
      ``Program.OwnerEntry.ownerSigned,``Program.OwnerEntry.marginCheck,``Program.OwnerEntry.accepted,
      ``Program.OwnerEntry.route,``Program.OwnerImage.read32,``Program.OwnerImage.read64,
      ``Program.OwnerImage.readable,``Program.OwnerScratch.marginFrame,``Program.OwnerScratch.marketFrame,
      ``Program.OwnerScratch.entry,``Program.Output.recover,``Program.Output.atWord,
      ``Program.OwnerOutput.written,``Program.OwnerOutput.execute,``Program.OwnerOutput.exactOutput,
      ``Program.AccountImage.keyEq,``Program.Address.marginCheck,``Program.Address.marketCheck,
      ``Program.OwnerAdmission.accounts,``Program.OwnerAdmission.commit,
      ``Program.OwnerAdmission.acceptedImage,``Program.OwnerAdmission.refused,
      ``Program.OwnerErrors.run,``Program.OwnerErrors.rollback,``Program.OwnerEvents.silent,
      ``Program.OwnerReceipt.agrees,``Program.OwnerProfile.prepare,``Program.OwnerProfile.receipt,
      ``Program.OwnerProfile.financial,``Program.OwnerRead.margin,``Program.OwnerRead.delegate,
      ``Program.StoreImage.put,``Program.OwnerPair.route,``Program.OwnerPair.prepared,
      ``Program.OwnerRetire.agrees,``Program.OwnerClock.timestamp,``Program.OwnerGrant.agrees,
      ``Program.OwnerPairSpec.retirement,``Program.OwnerPairSpec.delegation,
      ``Program.OwnerMargin.prepared,``Program.OwnerMargin.initialized,``Program.OwnerRoutes.entry,
      ``Program.OwnerDual.reversePut,``Program.OwnerClose.result,``Program.OwnerPosition.checked,
      ``Program.OwnerThree.fromProgram,``Program.OwnerThree.execute,``Program.OwnerTriple.decisions,
      ``Program.OwnerCloseSpec.receipt,``Program.OwnerCloseSpec.decisions,
      ``Program.EventBuffer.clock,``Program.EventBuffer.finish,``Program.OwnerEmit.emitted,
      ``Program.OwnerPay.paid,``Program.OwnerFlow.result,``Program.OwnerMove.receipt,
      ``Program.OwnerMove.decisions,``Program.OwnerSend.receipt,``Program.OwnerSend.decisions,
      ``Program.GovernProof.statusStep,``Program.GovernProof.statusReadback,
      ``Program.GovernCopy.signedStatus,``Program.GovernCopy.signedConfig,
      ``Program.GovernCopy.copyReadback,``Program.GovernCopy.configStep,
      ``Program.GovernRevision.signedRevision,``Program.GovernRevision.revisionStep,
      ``Program.GovernRevision.eventEmitted,``Program.GovernRole.signedRole,
      ``Program.GovernRole.badContext,``Program.GovernRole.renew,``Program.GovernRole.revoke,
      ``Program.GovernInput.version,``Program.GovernRoot.authority,``Program.GovernMarket.pair,``Program.GovernFive.status,
      ``Program.GovernFive.configure,``Program.GovernFive.accepted,``Program.GovernAccess.decision,
      ``Program.GovernRenew.receipt,``Program.GovernRisk.decision,``Program.GovernWords.guard,
      ``Program.GovernWrites.writes,``Program.GovernReport.inputs,``Program.GovernEmit.emitted,
      ``Program.GovernCommit.receipt,``Program.GovernCommit.accepted,
      ``Program.CreateRent.amount,``Program.CreateRent.payment,
      ``Program.RegisterProof.mark,``Program.RegisterProof.branch,``Program.RegisterProof.page,
      ``Program.RegisterProof.shardCapacity,``Program.RegisterProof.shardRange,``Program.RegisterFlat.flat,
      ``Program.ObserveProof.limit,``Program.ObserveProof.confidence,``Program.ObserveProof.boundary,
      ``Program.ObserveProof.publication,``Program.ObserveProof.fundingOffsets,``Program.ObserveRetain.late,
      ``Program.ActivateProof.index,``Program.ActivateProof.price,``Program.ActivateProof.consistent,
      ``Program.ActivateProof.coverage,``Program.ActivateProof.transition,
      ``Program.WideProof.product,``Program.WideProof.stepBounds,
      ``Program.WideProof.scanExact,``Program.WideProof.signed,
      ``Program.CashProof.step,``Program.CashProof.acceptance,
      ``Program.CashProof.exactGuard,``Program.CollectProof.digit,
      ``Program.CollectProof.exactDivision,``Program.CollectProof.budget,
      ``Program.CollectProof.portfolio,``Program.CollectProof.admitStep,
      ``Program.TickProof.floorExact,``Program.TickProof.representable,``Program.TickProof.envelope] do
    unless (env.find? n).any (·.isTheorem) do throwError "Missing program result {n}"
  logInfo m!"Checked dependencies of {count} program and proof declarations."
