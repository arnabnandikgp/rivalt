import Lean
import Venue

/-! Audit the elaborated environment, including generated theorems. A public
promise is a closed Prop definition in a statement module. Its proof must
have that exact type, so an extra hypothesis cannot discharge it. -/
open Lean

private def allowed : List Name := [``propext, ``Classical.choice, ``Quot.sound]

run_cmd do
  let env ← getEnv
  let mut checked : Nat := 0
  let mut promises : Array Name := #[]
  let mut proved : Array Name := #[]
  for (name, info) in env.constants do
    let some idx := env.getModuleIdxFor? name | continue
    let mod := env.header.moduleNames[idx.toNat]!
    unless (`Rivalt).isPrefixOf mod || (`Venue).isPrefixOf mod do continue
    if info.isTheorem || info.isAxiom then
      checked := checked + 1
      for ax in ← collectAxioms name do
        unless allowed.contains ax do throwError "{name} depends on {ax}"
    if [`Venue.Headline, `Venue.Never, `Venue.Exit].contains mod && info.type.isProp then
      unless info.isDefinition do throwError "Expected a definition for {name}"
      promises := promises.push name
    if mod == `Venue.Proofs && info.isTheorem then
      if let .const statement _ := info.type then
        proved := proved.push statement
  for name in promises do
    unless proved.contains name do throwError "No exact proof of {name}"
  unless promises.size == 9 do throwError "Review the public promise inventory: {promises}"
  logInfo m!"{promises.size} model promises have exact proofs. Checked dependencies of {checked} declarations."
