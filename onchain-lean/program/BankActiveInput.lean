import BankReopen

namespace Program.BankActiveInput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}

/-! Reject a repeated witness even if its earlier occurrence was not
a fee counter. No address, signer or header validity beyond serialization
is needed for this refusal. -/
theorem originals (wire : ValidSerializedInput s p xs len)
    (ok : Activate.entry p s = .ok () t) (low : 10 ≤ i) (hi : i < xs.length) :
    (descriptor xs i).isDup = false := by
  obtain ⟨count,a,b,c,d⟩ := ActivateRoute.shape wire ok
  have slot := wire.slotsValid i hi
  have eq := (List.getElem?_eq_some_iff.mp (BankTable.member hi)).choose_spec
  rw [eq] at slot
  apply BankShape.original slot
  have : i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 := by omega
  rcases this with rfl|rfl|rfl|rfl
  · exact a
  · exact b
  · exact c
  · exact d

theorem alias (wire : ValidSerializedInput s p xs len) (canonical : BankAlias.Canonical xs keys)
    (idx : i < xs.length) (low : 10 ≤ i) (prev : j < i) (same : keys j = keys i) :
    ∃ code scratch, Activate.entry p s = .err code scratch ∧
      OwnerReceipt.visible s (Activate.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  have dup := (canonical.repeated i idx).mpr ⟨j,prev,same⟩
  rw [originals wire ok low idx] at dup
  contradiction

theorem distinct (tab : Table s p xs len) (canonical : BankAlias.Canonical xs keys)
    (count : xs.length = 14) :
    [(row s p xs 10).account.key,(row s p xs 11).account.key,
      (row s p xs 12).account.key,(row s p xs 13).account.key].Nodup := by
  have diff (a b : Nat) (lt : a < b) (hi : b < xs.length) :
      (row s p xs a).account.key ≠ (row s p xs b).account.key := by
    rw [BankAlias.named canonical tab.original (by omega : a < xs.length),
        BankAlias.named canonical tab.original hi]
    exact (BankAlias.distinct canonical).mp tab.original b hi a lt
  simp only [List.nodup_cons,List.mem_cons,List.not_mem_nil,or_false,not_or,
    List.nodup_nil,not_false_eq_true,and_true]
  exact ⟨⟨diff _ _ (by decide) (by omega),diff _ _ (by decide) (by omega),
    diff _ _ (by decide) (by omega)⟩,⟨diff _ _ (by decide) (by omega),
    diff _ _ (by decide) (by omega)⟩,diff _ _ (by decide) (by omega)⟩

structure Bank (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (keys : Nat → Key) : Prop where
  table : Table s p xs len
  wide : 16 ≤ len
  canonical : BankAlias.Canonical xs keys
  count : xs.length = 14
  head : (message s p xs len).take 8 = ActivateRoute.tag
  state : Data xs 4 51
  risk : Data xs 5 243
  room : 1312 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

theorem link (h : Bank s p xs len e keys)
    (view : ActivateAdmission.View s (ActivateRoute.slots p xs len) e (rows s p xs)) :
    ActivateInput.Linked s p xs len (ActivateRoute.slots p xs len) e (rows s p xs) (message s p xs len) := by
  have tab := h.table
  have n := h.count
  have data := BankLayout.instruction tab.wire tab.below
  have st := slot tab h.state.index
  exact ⟨tab.wire,h.wide,n,rfl,h.head,
    by rw [message,BankWire.length];exact UInt64.le_iff_toNat_le.mp h.wide,data.2.1,data.1,
    ⟨fun _ => distinct tab h.canonical n,fun _ =>
      ⟨(slot tab (i := 10) (by omega)).info.marker,(slot tab (i := 11) (by omega)).info.marker,
       (slot tab (i := 12) (by omega)).info.marker,(slot tab (i := 13) (by omega)).info.marker⟩⟩,
    fun _ => view,st.data,(slot tab h.risk.index).data,BankTable.size.trans h.state.width,
    BankTable.size.trans h.risk.width,Nat.le_trans tab.below st.high,BankTable.next tab h.state h.risk.index,
    h.room,tab.below,h.aligned,h.slot,h.now⟩

end Program.BankActiveInput
