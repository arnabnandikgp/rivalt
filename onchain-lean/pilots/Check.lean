import Lean
import Pilot.Proofs

open Lean

run_cmd do
  let required := [``Pilot.fits_iff, ``Pilot.permits_iff, ``Pilot.accepts_iff,
    ``Pilot.accepted_total, ``Pilot.fee_rounding, ``Pilot.collection_and_exit,
    ``Pilot.deposit, ``Pilot.boundary]
  let env ← getEnv
  let mut checked := #[]
  for (name, info) in env.constants do
    let some idx := env.getModuleIdxFor? name | continue
    let mod := env.header.moduleNames[idx.toNat]!
    unless (`Pilot).isPrefixOf mod do continue
    if info.isTheorem || info.isAxiom then
      for ax in ← collectAxioms name do
        unless [``propext, ``Classical.choice, ``Quot.sound].contains ax do
          throwError "{name} depends on {ax}"
      if info.isTheorem && mod == `Pilot.Proofs then checked := checked.push name
  for name in required do
    unless checked.contains name do throwError "Missing pilot theorem {name}"
  logInfo m!"Checked {required.length} pilot results and their dependencies."
