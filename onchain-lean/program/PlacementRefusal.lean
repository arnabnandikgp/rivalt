import PlacementQuiet

namespace Program.PlacementRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementRoute (headers selected margin)
open PlacementAccess (outcome)
open CollectSequence (bind refused)
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {ma : Raw} {packed : Bool}

def Rejected (s : SvmState) (p height : Ptr) :=
  ∃ code t, PlacementEntry.run p height s = .err code t ∧ traceOf t = traceOf s

theorem early (s : SvmState) (ma count : Ptr) (packed : Bool)
    (bad : height ≠ 1 ∨ 74 < count.toNat) :
    ∃ code, PlacementEntry.access height count ma packed s = .err code s := by
  by_cases h : height = 1
  · have size : ¬ count ≤ 74 := by
      rw [UInt64.le_iff_toNat_le]
      exact Nat.not_le.mpr (bad.resolve_left (by simp [h]))
    have ok : SolanaM.require (height == 1) 6025 s = .ok () s := by rw [h];rfl
    rw [PlacementEntry.access,bind ok,decide_eq_false size]
    exact ⟨6011,rfl⟩
  · rw [PlacementEntry.access,beq_eq_false_iff_ne.mpr h]
    exact ⟨6025,rfl⟩

variable (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
include wire low

theorem fixedFailure (many : 10 ≤ xs.length)
    (fmt : PlaceShape.Format (BankWire.message s p xs len) packed) (height : Ptr)
    {code : Ptr} (bad : headers p len xs s = .err code t) :
    PlacementEntry.run p height s = .err code t ∧ traceOf t = traceOf s := by
  have fr := PlacementQuiet.headers p len xs s
  rw [bad] at fr
  rw [PlacementRoute.dispatch wire low many fmt,selected,refused bad]
  exact ⟨rfl,fr⟩

/-- No assumption of a valid message, margin, signer, order or remaining
account set. Earlier failures can change the code, but none of these
requests can commit, invoke a program or emit a placement event. -/
theorem blocked (bad : height ≠ 1 ∨ xs.length < 10 ∨ 74 < xs.length) :
    Rejected s p height := by
  by_cases small : xs.length < 10
  · exact ⟨_,s,PlacementRoute.few wire small height,rfl⟩
  have many := Nat.le_of_not_gt small
  by_cases valid : ∃ b, PlaceShape.Format (BankWire.message s p xs len) b
  · obtain ⟨b,fmt⟩ := valid
    cases checked : headers p len xs s with
    | err code t => exact ⟨code,t,fixedFailure wire low many fmt height checked⟩
    | ok _ t =>
      have fr := PlacementQuiet.headers p len xs s
      rw [checked] at fr
      obtain ⟨code,declined⟩ := early (height:=height) t (margin p xs) (UInt64.ofNat xs.length) b
        (by rw [MakerRoute.countEq wire];exact bad.imp_right (fun h => h.resolve_left small))
      refine ⟨code,t,?_,fr⟩
      rw [PlacementRoute.dispatch wire low many fmt,selected,bind checked,refused declined]
  · exact ⟨_,s,PlacementFormat.invalid wire low many (fun b fmt => valid ⟨b,fmt⟩) height,rfl⟩

theorem wrongMode (many : 10 ≤ xs.length)
    (fmt : PlaceShape.Format (BankWire.message s p xs len) packed)
    (fixed : headers p len xs s = .ok () t) (im : BytesAt t (margin p xs) ma.data)
    (width : ma.data.length = 1698) (cap : xs.length ≤ 74)
    (wrong : byte ma 78 ≠ (if packed then 0 else 1)) :
    PlacementEntry.run p 1 s = .err 6006 t ∧ traceOf t = traceOf s := by
  have fr := PlacementQuiet.headers p len xs s
  rw [fixed] at fr
  refine ⟨PlacementAccess.refusal wire low many fmt fixed im width ?_,fr⟩
  simp [outcome,Nat.not_lt.mpr cap,wrong]

end Program.PlacementRefusal
