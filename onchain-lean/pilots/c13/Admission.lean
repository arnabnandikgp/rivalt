import EntryProofs
import Pilot.Proofs
import LeanSVM.Svm.ElfStepBridge

/-! Financial facts for the event-bearing pilot, at the reads immediately
after the clock syscall. Account ownership and token program effects still
depend on the fixed pilot and the modeled platform. -/
set_option autoImplicit false
set_option maxHeartbeats 2100000
set_option maxRecDepth 8192
namespace Pilot.Admission
open LeanSVM LeanSVM.Verify Pilot.EventCustody
open LeanSVM.Svm LeanSVM.Compiler
open LeanSVM.Compiler.ExecutionContract LeanSVM.Compiler.ProgramRefinement
open LeanSVM.Compiler.LowerObservation LeanSVM.SBPF.AssembleSound
open LeanSVM.Verify.CpiSafeEntry LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeBound

private theorem execResult (p : Ptr) (b : Bool) (s t : SvmState) :
    AccountView.isExecutable p s = .ok b t ↔ b = (s.mem (p + ABI.accIsExecutableOffset) != 0) ∧ t = s := by
  constructor
  · intro h; cases h; exact ⟨rfl, rfl⟩
  · rintro ⟨rfl, rfl⟩; rfl

local macro "simple_read " h:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨val, st, rd, $h⟩ := rr
     first
       | rw [loadU64_ok_iff] at rd
       | rw [loadU32_ok_iff] at rd
       | rw [loadU16_ok_iff] at rd
       | rw [loadU8_ok_iff] at rd
       | rw [pubkeyEq_ok_iff] at rd
       | rw [require_ok_iff] at rd
       | (cases val; rw [AccountView.requireNonDup_ok_iff] at rd)
       | (unfold Input.numAccounts at rd; rw [rawLoadU64_ok_iff] at rd)
       | (unfold AccountView.dataLen at rd; rw [rawLoadU64_ok_iff] at rd)
       | (unfold check at rd; rw [require_ok_iff] at rd)
       | (rw [execResult] at rd)
     obtain ⟨_, eq⟩ := rd
     subst st
     try subst val))

private theorem recordResult {a b c d p : Ptr} {s t : SvmState}
    (h : record a b c d s = .ok p t) : p = AccountView.dataPtr a ∧ t = s := by
  unfold record at h
  iterate 8 simple_read h
  exact (pure_ok_iff ..).mp h

private theorem classicResult {a b c d : Ptr} {s t : SvmState} {x : Unit}
    (h : classic a b c d s = .ok x t) : t = s := by
  unfold classic at h
  iterate 21 simple_read h
  exact ((require_ok_iff ..).mp h).2

/-- Exact first pass through the collector, starting at the same bank
state and using the same input pointers as the accepted instruction. -/
def Planned (t : SvmState) (ctx pid domain margin token count : Ptr)
    (initial : UInt64) (u : SvmState) : Prop :=
  let start := ACC_MEM_LO + portfolioStart
  let slots := (t.readU32 (AccountView.dataPtr margin + 150)).toUInt64
  ∃ a b c d e f g,
    copyKey (ctx + 80) pid t = .ok () a ∧
    copyKey (ctx + 112) (AccountView.keyPtr domain) a = .ok () b ∧
    copyKey (ctx + 144) (AccountView.keyPtr margin) b = .ok () c ∧
    storeU64 ctx 40 0 c = .ok () d ∧
    AccountView.nextCursor token d = .ok start e ∧
    storeU8 ctx 56 0 e = .ok () f ∧
    storeU64 ctx 64 (count - 9) f = .ok () g ∧
    collect ctx start (AccountView.dataPtr margin + 154) slots g = .ok initial u

def Financial (t : SvmState) (ctx pid domain margin token count ix l v : Ptr) : Prop :=
  let m := AccountView.dataPtr margin
  let tag := t.readU64 (ix + 0)
  let amount := (t.readU64 (ix + 8)).toNat
  let cash := (t.readU64 (m + 83)).toNat
  let active := (t.readU64 (l + 44)).toNat
  let settlement := (t.readU64 (l + 60)).toNat
  let other := (t.readU64 (l + 52)).toNat
  let physical := (t.readU64 (v + 64)).toNat
  let slots := (t.readU32 (m + 150)).toUInt64.toNat
  0 < amount ∧ amount ≤ cap.toNat ∧ slots ≤ 16 ∧ cash ≤ active ∧
    active + settlement + other ≤ physical ∧
    ((tag = 0x22a16d949c4612b7 ∧
       ∃ initial u, Planned t ctx pid domain margin token count initial u ∧
         (u.readU64 (m + 91)).toNat + initial.toNat + slots + amount ≤ cash) ∨
     (tag = 0xb6f2e15289c623f2 ∧ active + settlement + other + amount ≤ cap.toNat))

def Accepted (s : SvmState) : Prop :=
  ∃ owner domain margin ledger mint auth vault wallet token ix pid,
    Input.parse9 ACC_MEM_LO s = .ok (owner, domain, margin, ledger, mint, auth,
        vault, wallet, token, ix, pid) s ∧
    9 ≤ s.readU64 ACC_MEM_LO ∧ s.readU64 ACC_MEM_LO ≤ 57 ∧
    AccountView.isSigner owner s = .ok true s ∧ ix.len = 16 ∧
    ∃ ctx u t, stackAlloc 176 s = .ok ctx u ∧ getClock (ctx + 40) u = .ok 0 t ∧
      Financial t ctx pid domain margin token (s.readU64 ACC_MEM_LO) ix.ptr (AccountView.dataPtr ledger)
        (AccountView.dataPtr vault)

local macro "observe_step " h:ident " as " name:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h
     clear $h
     obtain ⟨_, _, $name, $h⟩ := rr))

local macro "checked_step " h:ident " as " name:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨_, st, rd, $h⟩ := rr
     obtain ⟨$name, eq⟩ := (require_ok_iff ..).mp rd; subst st))

theorem source {s z : SvmState} {specs : List SerializedAccSpec} {size : UInt64}
    (valid : ValidSerializedInput s ACC_MEM_LO specs size)
    (run : entry ACC_MEM_LO s = .ok () z) : Accepted s := by
  unfold entry at run
  simple_read run
  checked_step run as count
  simp only [Bool.and_eq_true, decide_eq_true_eq] at count
  have enough : 9 ≤ specs.length := by
    have ge : (9 : UInt64) ≤ s.readU64 ACC_MEM_LO := count.1
    rw [valid.numAccsEq, UInt64.le_iff_toNat_le, UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt valid.lenLt64] at ge
    exact ge
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨a, t, parsed, run⟩ := rr)
  have p := RouteProof.parseNine valid enough
  rw [p] at parsed
  cases parsed
  iterate 12 simple_read run
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨b, u, signer, run⟩ := rr)
  have eq : u = s := by cases signer; rfl
  subst u
  checked_step run as sig
  checked_step run as size16
  subst b
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨ctx, st, alloc, run⟩ := rr)
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨rc, bank, clock, run⟩ := rr)
  checked_step run as rc0
  have zero := beq_iff_eq.mp rc0
  subst rc
  refine ⟨_, _, _, _, _, _, _, _, _, _, _, p, count.1, count.2, signer,
    beq_iff_eq.mp size16, ctx, st, bank, alloc, clock, ?_⟩
  -- Clock, three records, five key checks, ledger and margin flags,
  -- classic SPL relationships, then vault and wallet authorities.
  iterate 4 simple_read run
  iterate 3
    have rr := (bind_ok_iff ..).mp run
    clear run
    obtain ⟨addr, st, rd, run⟩ := rr
    obtain ⟨addrEq, stEq⟩ := recordResult rd
    subst addr st
  iterate 13 simple_read run
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨_, st, rd, run⟩ := rr
   have eq := classicResult rd; subst st)
  iterate 4 simple_read run
  simple_read run
  simple_read run
  checked_step run as tag
  simple_read run
  checked_step run as amount
  iterate 5 simple_read run
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨_, _, r1, run⟩ := rr)
  obtain ⟨_, rfl, add1, rfl⟩ := (checkedAdd64_ok_iff ..).mp r1
  (have rr := (bind_ok_iff ..).mp run; clear run; obtain ⟨_, _, r2, run⟩ := rr)
  obtain ⟨_, rfl, add2, rfl⟩ := (checkedAdd64_ok_iff ..).mp r2
  checked_step run as backing
  simple_read run
  checked_step run as bounded
  simp only [Bool.and_eq_true, decide_eq_true_eq, UInt64.le_iff_toNat_le,
    UInt64.lt_iff_toNat_lt, UInt64.toNat_zero, add2, add1] at amount backing bounded
  dsimp only [Financial]
  refine ⟨amount.1, amount.2, bounded, backing.1.1, ?_, ?_⟩
  · rw [Nat.add_assoc]
    exact backing.2
  split at run
  · rename_i wd
    left
    refine ⟨beq_iff_eq.mp wd, ?_⟩
    -- The session, account count and two header bytes are checked
    -- before copying the three keys. All six operations are read-only.
    iterate 6 simple_read run
    observe_step run as a1
    observe_step run as a2
    observe_step run as a3
    observe_step run as reset
    observe_step run as cursor
    checked_step run as start
    rw [← beq_iff_eq.mp start] at cursor
    observe_step run as phase
    observe_step run as countWrite
    obtain ⟨initial, u, plan, rest⟩ := (bind_ok_iff ..).mp run
    obtain ⟨_, _, loaded, rest'⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨rfl, rfl⟩ := (loadU64_ok_iff ..).mp loaded
    obtain ⟨_, _, add, remaining⟩ := (bind_ok_iff ..).mp rest'
    obtain ⟨_, _, exactHold, _⟩ := (checkedAdd64_ok_iff ..).mp add
    checked_step remaining as allowed
    have ok := (permits_iff ..).mp allowed
    rw [exactHold] at ok
    exact ⟨initial, _, ⟨_, _, _, _, _, _, _, a1, a2, a3, reset, cursor, phase, countWrite, plan⟩, ok.2⟩
  · rename_i dep
    right
    checked_step run as room
    rw [Bool.or_eq_true] at tag
    simp only [Bool.and_eq_true, decide_eq_true_eq, UInt64.le_iff_toNat_le] at room
    refine ⟨beq_iff_eq.mp (tag.resolve_left dep), ?_⟩
    have lim := room.2
    rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by
      have bound : cap.toNat + cap.toNat < 2 ^ 64 := by decide
      exact Nat.lt_of_le_of_lt (Nat.add_le_add (by rw [add2, add1]; exact backing.1.2) amount.2) bound),
      add2, add1, ← Nat.add_assoc] at lim
    exact lim

/-- The binary theorem refers to the same successful execution, including
account memory, CPI trace, return data and ordered logs. -/
def Outcome (s : SvmState) (z : Output) : Prop :=
  Accepted s ∧ ∃ post, entry ACC_MEM_LO s = .ok () post ∧
    AccMemEq (machineSvmState z) post ∧ z.finalHost.cpiCalls = post.cpiCalls ∧
    z.finalHost.returnData = post.returnData ∧
    z.finalHost.returnDataProgramId = post.returnDataProgramId ∧ z.finalHost.logs = post.logs

theorem machine {so : ByteArray} (elf : CertifiedElf so entry) (outputs : CertifiedOutputs so entry)
    {c metas signers data progId cpi linked returns z}
    (ran : ElfRan so c metas signers data progId cpi linked returns z) :
    Outcome (instrStart c metas signers data progId cpi linked returns) z := by
  let s := instrStart c metas signers data progId cpi linked returns
  cases h : entry ACC_MEM_LO s with
  | err code post => exact (elf.err _ _ _ _ _ _ _ _ _ _ _ ran.solana h ran.runs ran.succeeded).elim
  | ok result post =>
    cases result
    have mem : AccMemEq s (serializeTx c metas signers data progId) := fun _ _ => rfl
    have valid := validSerializedInput_of_accMemEq mem (serializeTx_valid_input c metas signers data progId
      ran.solana.bounds.1 ran.solana.bounds.2.1 ran.solana.bounds.2.2)
    obtain ⟨out, halts, _, agree⟩ := outputs _ _ _ _ _ _ _ _ _ ran.solana h
    rw [rawMachineHalts_deterministic _ _ _ _ _ ran.runs halts]
    exact ⟨source valid h, post, h, agree⟩

end Pilot.Admission

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.Admission."
