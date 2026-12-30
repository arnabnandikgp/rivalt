import LeanSVM.Compiler.CertifyDriver

/-! Compiler diagnostic for the Solana invocation depth.
The pinned compiler has no Lean primitive for sol_get_stack_height.
The closed source wrapper supplies zero. Bind only its second argument to the
runtime syscall. The input pointer and the entire handler are left intact.
The check expects a refusal. It never writes a linked program. -/
open Lean LeanSVM.Compiler

namespace OrderRuntime

def attach (prog : Program) : Except String Program := do
  let e := prog.entry
  let some block := e.blocks[0]? | throw "missing entry block"
  unless e.params == #[0] && block.id == 0 && block.params.isEmpty do
    throw "unexpected entry ABI"
  let [.constImm 1 0, .callTagWord tag word label #[0,1]] := block.stmts.toList
    | throw "expected only a depth argument and a two-argument handler call"
  let linked := {block with stmts := #[
    .syscall (some 1) "sol_get_stack_height" #[],
    .callTagWord tag word label #[0,1]]}
  return {prog with entry := {e with blocks := e.blocks.set! 0 linked}}

def probe (env : Environment) : Except String Unit := do
  let original ← compileEntrypointCertifiedWith .strict env `Program.OrderClose.closed {}
  let linked ← attach original.rawProg
  let expected := "TraceSpillSafe violation in 'Program.OrderClose.closed': unsupported syscall sol_get_stack_height"
  match compileGate true linked with
  | some why => unless why == expected do throw why
  | none => throw "Review stack-height binding and retire the two depth fixtures"

end OrderRuntime

def main : IO Unit := do
  initSearchPath (← findSysroot)
  let env ← importModules #[{module := `OrderClose}] {}
  match OrderRuntime.probe env with
  | .error err => throw (IO.userError err)
  | .ok () => IO.println "F074 reproduced. Pinned spill check refuses sol_get_stack_height."
