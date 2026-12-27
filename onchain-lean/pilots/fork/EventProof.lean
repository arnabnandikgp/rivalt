import EventOrder
import LeanSVM.Verify.StructUpdateAuto
import LeanSVM.Svm.ElfStepBridge

/-! On successful execution the two events contain the original input slices,
in order. Input memory is a pair of byte ranges, without a claim that those
bytes describe an authorized transition or even a well-formed record. -/
set_option autoImplicit false
namespace Pilot.EventOrder
open LeanSVM LeanSVM.Verify LeanSVM.Verify.StructUpdateAuto LeanSVM.Svm
open LeanSVM.Compiler LeanSVM.Compiler.ExecutionContract LeanSVM.Compiler.ProgramRefinement
open LeanSVM.Compiler.LowerObservation LeanSVM.SBPF.AssembleSound

def line (s : SvmState) (src : Ptr) (size : Nat) : String :=
  "Program data: " ++ LogData.encode (s.readBytes src size)

private theorem slice {s t : SvmState} {a b : Ptr} {n : Nat}
    (bytes : ∀ i, i < n → s.mem (a + UInt64.ofNat i) = t.mem (b + UInt64.ofNat i)) :
    s.readBytes a n = t.readBytes b n := by
  induction n generalizing a b with
  | zero => rfl
  | succ n ih =>
    simp only [SvmState.readBytes, SvmState.readU8]
    rw [List.cons.injEq]
    refine ⟨by simpa using bytes 0 (Nat.zero_lt_succ _), ih ?_⟩
    intro i hi
    simpa only [UInt64.add_assoc, UInt64.ofNat_add, show UInt64.ofNat 1 = 1 from rfl, UInt64.add_comm 1] using
      bytes (i + 1) (Nat.succ_lt_succ hi)

private theorem send {s t : SvmState} {buf n : Ptr}
    (room : buf.toNat + 16 + n.toNat ≤ 2 ^ 64)
    (run : Events.send buf n s = .ok () t) :
    t.logs = s.logs ++ [line s (buf + 16) n.toNat] ∧ t.stackSp = s.stackSp ∧
      ∀ x : Ptr, buf.toNat + 16 ≤ x.toNat → t.mem x = s.mem x := by
  unfold Events.send at run
  obtain ⟨_, _, w, r⟩ := (bind_ok_iff ..).mp run
  obtain rfl := (storeU64_ok_iff ..).mp w
  obtain ⟨_, _, w, r⟩ := (bind_ok_iff ..).mp r
  obtain rfl := (storeU64_ok_iff ..).mp w
  simp only [UInt64.add_zero, sysLogData, SvmStep.ok.injEq] at r
  obtain ⟨_, rfl⟩ := r
  let p := (s.writeU64 buf (buf + 16)).writeU64 (buf + 8) n
  have eightNat : (8 : UInt64).toNat = 8 := rfl
  have eight : (buf + 8).toNat = buf.toNat + 8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have keep (x : Ptr) (hx : buf.toNat + 16 ≤ x.toNat) : p.mem x = s.mem x := by
    unfold p
    rw [mem_writeU64_outside_span _ _ _ _ (by omega) (by unfold inSpan; omega),
      mem_writeU64_outside_span _ _ _ _ (by omega) (by unfold inSpan; omega)]
  refine ⟨?_, rfl, keep⟩
  have ptr : p.readU64 buf = buf + 16 := by
    unfold p
    rw [readU64_writeU64_disjoint_span _ _ _ _ (by omega) (by omega)
      (by unfold spansDisjoint; omega), SvmState.readU64_writeU64_same]
  have size : p.readU64 (buf + 8) = n := SvmState.readU64_writeU64_same _ _ _
  have bytes : p.readBytes (buf + 16) n.toNat = s.readBytes (buf + 16) n.toNat := by
    apply slice
    intro i hi
    have h16 : (buf + 16).toNat = buf.toNat + 16 :=
      u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
    exact keep _ (by rw [u64_add_ofNat_toNat_noWrap (k := i) (by omega)]; omega)
  change s.logs ++ ["Program data: " ++ String.intercalate " " (LogData.fields p buf 1)] = _
  rw [LogData.fields, ptr, size, bytes, LogData.fields]
  rfl


private def emit (cap src n : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc cap
  memcpy (buf + 16) src n
  Events.send buf n

private theorem frame {s t : SvmState} {cap src n buf : Ptr}
    (start : s.stackSp - ((cap + 7) &&& 0xFFFFFFFFFFFFFFF8) = buf)
    (below : buf.toNat + 16 + n.toNat ≤ ACC_MEM_LO.toNat)
    (fits : src.toNat + n.toNat ≤ 2 ^ 64)
    (run : emit cap src n s = .ok () t) :
    t.stackSp = buf ∧ t.logs = s.logs ++ [line s src n.toNat] ∧
      ∀ x : Ptr, ACC_MEM_LO.toNat ≤ x.toNat → t.mem x = s.mem x := by
  have top := ACC_MEM_LO.toNat_lt
  have off : (buf + 16).toNat = buf.toNat + 16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  unfold emit at run
  obtain ⟨p, a, alloc, r⟩ := (bind_ok_iff ..).mp run
  obtain ⟨eq, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have : p = buf := eq.trans start
  clear eq
  subst p
  obtain ⟨_, b, cp, r⟩ := (bind_ok_iff ..).mp r
  have fx := memcpy_step cp
  obtain ⟨logs, sp, keep⟩ := send (by omega) r
  have bounds : (buf + 16).toNat + n.toNat ≤ 2 ^ 64 := by omega
  have before : b.logs = s.logs := by
    unfold memcpy sysMemcpy at cp
    split at cp
    · cases cp
    · rw [ite_eq_left (by simp only [Bool.and_eq_true, decide_eq_true_eq]; exact ⟨bounds, fits⟩)] at cp
      cases cp
      rfl
  have bytes : b.readBytes (buf + 16) n.toNat = s.readBytes src n.toNat :=
    slice (fx.byte ⟨bounds, fits⟩)
  refine ⟨sp.trans fx.stack, ?_, ?_⟩
  · rw [logs, before, line, line, bytes]
  · intro x high
    rw [keep x (by omega)]
    exact fx.mem x (fun touched => by
      have := (SymExec.WSpan.iff_inSpan bounds).mp touched
      unfold inSpan at this
      omega)

def ordered (s : SvmState) : List String :=
  s.logs ++ [line s ACC_MEM_LO 245, line s (ACC_MEM_LO + 245) 178]

theorem source {s t : SvmState} (init : s.stackSp = stackCell)
    (run : entry ACC_MEM_LO s = .ok () t) : t.logs = ordered s := by
  unfold entry at run
  obtain ⟨_, mid, first, second⟩ := (bind_ok_iff ..).mp run
  obtain ⟨sp, left, keep⟩ := frame (cap := 264) (src := ACC_MEM_LO) (n := 245)
    (buf := stackCell - 264) (by rw [init]; rfl) (by decide) (by decide) first
  have right := (frame (cap := 200) (src := ACC_MEM_LO + 245) (n := 178)
    (buf := stackCell - 264 - 200) (by rw [sp]; rfl) (by decide) (by decide) second).2.1
  have tail : mid.readBytes (ACC_MEM_LO + 245) 178 = s.readBytes (ACC_MEM_LO + 245) 178 := by
    apply slice
    intro i hi
    have bound : (ACC_MEM_LO + 245).toNat + 178 ≤ 2 ^ 64 := by decide
    have low : ACC_MEM_LO.toNat ≤ (ACC_MEM_LO + 245).toNat := by decide
    exact keep _ (by rw [u64_add_ofNat_toNat_noWrap (k := i) (by omega)]; omega)
  rw [right, left, List.append_assoc]
  unfold ordered line
  change _ ++ [_, "Program data: " ++ LogData.encode (mid.readBytes (ACC_MEM_LO + 245) 178)] = _
  rw [tail]
  rfl

theorem machine {so : ByteArray} (elf : CertifiedElf so entry) (outputs : CertifiedOutputs so entry)
    {c metas signers data progId cpi linked returns z}
    (ran : ElfRan so c metas signers data progId cpi linked returns z) :
    z.finalHost.logs = ordered (instrStart c metas signers data progId cpi linked returns) := by
  let s := instrStart c metas signers data progId cpi linked returns
  cases h : entry ACC_MEM_LO s with
  | err code post => exact (elf.err _ _ _ _ _ _ _ _ _ _ _ ran.solana h ran.runs ran.succeeded).elim
  | ok result post =>
    cases result
    obtain ⟨out, halts, _, _, _, _, _, logs⟩ := outputs _ _ _ _ _ _ _ _ _ ran.solana h
    rw [rawMachineHalts_deterministic _ _ _ _ _ ran.runs halts, logs]
    exact source rfl h

end Pilot.EventOrder

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.EventOrder."
