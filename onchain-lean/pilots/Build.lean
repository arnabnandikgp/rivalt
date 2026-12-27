import LeanSVM.Compiler.CertifyDriver

/-! Emit the test executable with the compatibility compiler, including the
static spill check. Apply all additional strict-mode checks to that very
same result. Report refusals independently of the runtime experiment. -/
open Lean LeanSVM.Compiler

def main (args : List String) : IO Unit := do
  initSearchPath (← findSysroot)
  let [pilot, out] := args | throw <| IO.userError "expected pilot name and ELF path"
  unless ["Custody", "Select", "Quotes", "EventCustody"].contains pilot do
    throw <| IO.userError "unknown pilot"
  let mod := (`Pilot).str pilot
  let entry := mod.str "entry"
  let env ← importModules #[{module := mod}] {}
  let r ← IO.ofExcept (compileEntrypointCertified env entry)
  IO.FS.writeBinFile out r.elfBytes
  IO.println s!"{entry} compatibility ELF: {r.elfBytes.size} bytes"
  match certifyModeStages .strict env entry {} r with
  | .error msg => throw <| IO.userError msg
  | .ok checked =>
    unless checked.elfBytes.data == r.elfBytes.data && checked.translationValid do
      throw <| IO.userError "strict result mismatch"
    IO.println s!"{entry} strict validation passed (kernel certificate still required)"
