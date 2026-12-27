import QuoteEffect

/-! The actual invocation and decoder are linked. Success consumes 392
bytes of stack and identifies the response of that specific call. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiInvokeAuto LeanSVM.Verify.CpiSafeFrame

def answer (s : SvmState) (buf : Ptr) :=
  s.cpiReturnDataHandler s.mem (decodeCpiInvocation s.mem buf (buf + 72) 2 0 0
    s.callerProgramId s.txDataAllocated s.callerSlotPrivileges
    s.slot s.epochStartTimestamp s.epoch s.leaderScheduleEpoch s.unixTimestamp s.rent s.callerSlots)

structure Leg (book price producer leg : Ptr) : Prop where
  bookWindow : AccWindow book
  priceWindow : AccWindow price
  programLow : ACC_MEM_LO.toNat ≤ producer.toNat
  programHigh : producer.toNat + 88 ≤ 2 ^ 64
  requestLow : ACC_MEM_LO.toNat ≤ leg.toNat
  requestHigh : leg.toNat + 174 ≤ 2 ^ 64

private theorem geometry {book price producer leg buf : Ptr}
    (input : Leg book price producer leg) (room : buf.toNat + 392 ≤ ACC_MEM_LO.toNat) :
    ReplyLayout buf (AccountView.keyPtr producer) leg := by
  obtain ⟨_, _, low, high, req, fit⟩ := input
  have key : (AccountView.keyPtr producer).toNat = producer.toNat + 8 := by
    change (producer + 8).toNat = _
    rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by change producer.toNat + 8 < _; omega)]
    rfl
  exact ⟨by omega, by omega, by omega, fit⟩

structure Confirmed (book price producer leg : Ptr) (s : SvmState) (amount : Ptr) (t : SvmState) : Prop where
  stack : t.stackSp = s.stackSp - 392
  trace : ∃ before after : SvmState,
    let buf := s.stackSp - 392
    marshalLayout .metasFirst (layout buf book price) producer ⟨leg, 142⟩ {s with stackSp := buf} = .ok () before ∧
    sysInvokeSignedC buf (buf + 72) 2 0 0 before = .ok 0 after ∧
    receive buf producer leg 0 after = .ok amount t ∧
    (after.returnData.length < 2 ^ 64 →
      answer before buf = some (after.returnDataProgramId, after.returnData) ∧ Accepted after producer leg amount)

private theorem validated {s t : SvmState} {book price producer leg : Ptr} {u : Unit}
    (ok : validate book price producer leg s = .ok u t) : t = s := by
  unfold validate at ok
  simp only [bind_ok_iff, require_ok_iff, pubkeyEq_ok_iff, loadU64_ok_iff] at ok
  obtain ⟨_, _, rd, _, _, ⟨_, rfl⟩, _, _, ⟨_, rfl⟩, _, _, ⟨_, rfl⟩, _, _, ⟨_, rfl⟩,
    _, _, ⟨_, rfl⟩, _, _, ⟨_, rfl⟩, _, rfl⟩ := ok
  cases rd
  rfl

private theorem marshal_stack {s u : SvmState} {buf book price producer leg : Ptr}
    (input : Leg book price producer leg)
    (room : buf.toNat + 392 = s.stackSp.toNat) (high : s.stackSp.toNat ≤ stackCell.toNat)
    (run : marshalLayout .metasFirst (layout buf book price) producer ⟨leg, 142⟩
      {s with stackSp := buf} = .ok () u) : u.stackSp = buf := by
  have fits : (layout buf book price).Fits buf s.stackSp :=
    CpiBufLayout.Fits.of_metasFirst (Nat.le_refl _) (by change buf.toNat + 40 + 16 * 2 + 56 * 2 ≤ _; omega)
      (Nat.le_trans high (by decide)) (by change 2 ≤ 255; decide) (by change 2 ≤ 255; decide)
  have scratch : CpiScratchFrame buf s.stackSp s {s with stackSp := buf} :=
    { sp := rfl, handler := rfl, caller := rfl, txAlloc := rfl, slot := rfl, trace := rfl,
      privileges := rfl, outside := fun _ _ => rfl }
  have windows : ∀ a ∈ (layout buf book price).views, AccWindow a := by
    intro a h
    change a ∈ [book, price] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    rcases h with rfl | rfl
    · exact input.bookWindow
    · exact input.priceWindow
  exact (marshalLayout_spec fits scratch (Nat.le_refl _) windows run).2.sp

set_option maxHeartbeats 700000 in
theorem confirmed {s z : SvmState} {book price producer leg : Ptr} {next : Ptr → SolanaM Unit}
    (input : Leg book price producer leg) (low : 392 ≤ s.stackSp.toNat) (high : s.stackSp.toNat ≤ stackCell.toNat)
    (run : (Quotes.confirm book price producer leg >>= next) s = .ok () z) :
    ∃ amount t, Confirmed book price producer leg s amount t ∧ next amount t = .ok () z := by
  rw [split_confirm] at run
  obtain ⟨_, v, check, r₁⟩ := (bind_ok_iff ..).mp run
  have same := validated check
  subst v
  obtain ⟨buf, w, alloc, r₂⟩ := (bind_ok_iff ..).mp r₁
  obtain ⟨hp, eq⟩ := (stackAlloc_ok_iff ..).mp alloc
  subst w
  change buf = s.stackSp - 392 at hp
  have pos : buf.toNat + 392 = s.stackSp.toNat := by
    have le : (392 : UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr low
    rw [hp, UInt64.toNat_sub_of_le _ _ le]
    change s.stackSp.toNat - 392 + 392 = _
    omega
  have room : buf.toNat + 392 ≤ ACC_MEM_LO.toNat := by rw [pos]; exact Nat.le_trans high (by decide)
  obtain ⟨⟨⟩, before, marshal, r₃⟩ := (bind_ok_iff ..).mp r₂
  obtain ⟨rc, after, call, r₄⟩ := (bind_ok_iff ..).mp r₃
  obtain ⟨amount, t, read, rest⟩ := (bind_ok_iff ..).mp r₄
  have zero : rc = 0 := by
    obtain ⟨_, _, ok, _⟩ := (bind_ok_iff ..).mp read
    exact beq_iff_eq.mp ((require_ok_iff ..).mp ok).1
  subst rc
  have m := marshal_stack input pos high marshal
  have c := (sysInvokeSignedC_preserves_caller_meta _ _ _ _ _ _ _ _ call).1
  have r := ((receive_local producer leg 0 room).2 _ _ _ read).stack
  refine ⟨amount, t, ⟨r.trans (c.trans (m.trans hp)), before, after, ?_⟩, rest⟩
  rw [← hp]
  refine ⟨marshal, call, read, fun size => ?_⟩
  have ok := (accepted (geometry input room) size read).2
  exact ⟨current_reply call ok.full, ok⟩

end Pilot.QuoteGuard
