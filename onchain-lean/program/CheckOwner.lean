import Lean
import OwnerDelegate

open Lean
run_cmd do
  let env ← getEnv
  let mut count : Nat := 0
  for (name, info) in env.constants do
    let some idx := env.getModuleIdxFor? name | continue
    let mod := env.header.moduleNames[idx.toNat]!
    unless mod == `OwnerDelegate || mod == `OwnerProof || mod == `Owner do continue
    if info.isTheorem || info.isAxiom then
      count := count + 1
      for ax in ← collectAxioms name do
        unless [``propext,``Classical.choice,``Quot.sound].contains ax do
          throwError "{name} depends on {ax}"
  for n in [``Program.OwnerProof.moveStep,``Program.OwnerProof.moveReadback,
      ``Program.OwnerProof.bumpStep,``Program.OwnerProof.nextReadback,
      ``Program.OwnerProof.checkLeg,``Program.OwnerProof.correctLeg,
      ``Program.OwnerProof.clearLegOutcome,``Program.OwnerProof.clearMarginOutcome,
      ``Program.OwnerDelegate.revoke,``Program.OwnerDelegate.issue,``Program.OwnerDelegate.saveStep] do
    unless (env.find? n).any (·.isTheorem) do throwError "Missing owner result {n}"
  logInfo m!"Checked dependencies of {count} program and proof declarations."
