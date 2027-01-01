import PlacementAccess

namespace Program.PlacementFormat
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceShape (Format)
open PlacementRoute (selected)
open CollectSequence (bind refused)
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}

def PureRead {α : Type} (op : SolanaM α) :=
  ∀ s, (∃ q, op s = .ok q s) ∨ op s = .err Err.invalidInstructionData s

theorem step {α β : Type} {op : SolanaM α} {f : α → SolanaM β}
    (h : PureRead op) (tail : ∀ x, PureRead (f x)) : PureRead (op >>= f) := by
  intro s
  rcases h s with ⟨q,ok⟩|err
  · rw [bind ok];exact tail q s
  · exact .inr (refused err f)

theorem check (b : Bool) : PureRead (SolanaM.require b Err.invalidInstructionData) := by
  intro s
  cases b
  · exact .inr rfl
  · exact .inl ⟨(),rfl⟩

theorem flags (p : Ptr) : PureRead (PlaceWire.flags p) := by
  unfold PlaceWire.flags
  iterate 4
    apply step (fun _ => .inl ⟨_,rfl⟩)
    intro
  exact check _

theorem decode (p len : Ptr) (packed : Bool) : PureRead (PlaceWire.decode p len packed) := by
  unfold PlaceWire.decode
  apply step (check _)
  intro
  apply step (fun _ => .inl ⟨_,rfl⟩)
  intro
  apply step (check _)
  intro
  apply step (flags _)
  intro
  apply step (fun _ => .inl ⟨_,rfl⟩)
  intro
  apply step (check _)
  exact fun _ _ => .inl ⟨_,rfl⟩

variable (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
include wire low

theorem invalid (many : 10 ≤ xs.length)
    (bad : ∀ packed, ¬ Format (BankWire.message s p xs len) packed) (height : Ptr) :
    PlacementEntry.run p height s = .err Err.invalidInstructionData s := by
  rw [PlacementRoute.route wire many,PlacementRoute.body,PlacementEntry.request]
  by_cases width : len ≥ 8
  · have ok : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
    let ix := OwnerPair.message p xs
    have read : loadU64 ix 0 s = .ok (s.readU64 ix) s := by
      rw [loadU64_ok_iff,UInt64.add_zero];exact ⟨rfl,rfl⟩
    rw [bind ok,bind read]
    let b := s.readU64 ix == PlaceWire.tag true
    cases decode ix len b s with
    | inl yes =>
      obtain ⟨q,op⟩ := yes
      have im := (BankLayout.instruction wire low).2.1
      have size : len.toNat = (BankWire.message s p xs len).length := by
        rw [BankWire.message,BankWire.length]
      exact (bad b ((PlaceDecode.complete im size).mp op).1).elim
    | inr no => exact refused no _
  · rw [decide_eq_false width];rfl

theorem accepted :
    PlacementEntry.run p height s = .ok () t ↔
      10 ≤ xs.length ∧ ∃ packed, Format (BankWire.message s p xs len) packed ∧
        selected p len height xs packed s = .ok () t := by
  constructor
  · intro ok
    have many : 10 ≤ xs.length := by
      by_cases h : xs.length < 10
      · rw [PlacementRoute.few wire h] at ok;cases ok
      · omega
    refine ⟨many,?_⟩
    by_cases h : ∃ packed, Format (BankWire.message s p xs len) packed
    · obtain ⟨packed,fmt⟩ := h
      exact ⟨packed,fmt,(PlacementRoute.dispatch wire low many fmt height).symm.trans ok⟩
    · rw [invalid wire low many (fun b fmt => h ⟨b,fmt⟩)] at ok;cases ok
  · rintro ⟨many,b,fmt,ok⟩
    exact (PlacementRoute.dispatch wire low many fmt height).trans ok

end Program.PlacementFormat
