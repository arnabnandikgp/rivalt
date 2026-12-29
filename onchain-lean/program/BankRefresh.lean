import BankRefreshFields

namespace Program.BankRefresh
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {d m st a b f r : Raw} {ev : Bytes} {profile : UInt8}
variable {x : ObserveMarkRoute.Slots}

/-! The exception for a first publication concerns the source sequence.
A new configuration alone does not permit a repeat from the same feed. -/
def New (st a f : Raw) :=
  word a 111 ≠ 0 →
    (key a 79 = f.account.key ∧ word a 111 < word f 46) ∨
    (key a 79 ≠ f.account.key ∧ word a 169 < word st 42)

def Rule (e : Env) (lookup : Derive) (m st a f : Raw) :=
  ObserveFeed.Trusted lookup m f ∧ ObservePrice.Valid m a f ∧
  ObserveApprove.Current e.clock a f ∧ New st a f ∧ (word a 230).toNat+1 < 2^64

theorem request :
    (∃ r ev, Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev)) ↔
      Rule e lookup m st a f := by
  constructor
  · rintro ⟨r,ev,yes⟩
    obtain ⟨feed,approve,seq,next,_⟩ := (ObserveRefresh.host ..).mp yes
    obtain ⟨price,time,src⟩ := (ObserveApprove.allowed ..).mp approve
    exact ⟨feed,price,time,(Observation.source_iff ..).mp src,
      (BankActivate.successor _).mp ⟨seq,Transfer.next_iff.mp next⟩⟩
  · rintro ⟨feed,price,time,src,space⟩
    obtain ⟨seq,one⟩ := (BankActivate.successor _).mpr space
    exact ⟨_,_,(ObserveRefresh.host ..).mpr ⟨feed,(ObserveApprove.allowed ..).mpr
      ⟨price,time,(Observation.source_iff ..).mpr src⟩,seq,Transfer.next_iff.mpr one,rfl,rfl⟩⟩

theorem plain (h : ObserveMarkEntry.Linked s p xs len x e lookup d m st a f) :
    GovernProof.Success (Observe.entry p s) ↔
    ObserveAccess.Readable e d m st a 1 ∧ Rule e lookup m st a f := by
  rw [GovernProof.Success,ObserveMarkEntry.accepted h,← request]
  constructor
  · rintro ⟨r,ev,host⟩
    obtain ⟨admit,yes⟩ := (ObserveMarkEntry.host ..).mp host
    exact ⟨admit,r,ev,yes⟩
  · rintro ⟨admit,r,ev,yes⟩
    exact ⟨r,ev,(ObserveMarkEntry.host ..).mpr ⟨admit,yes⟩⟩

theorem funded (h : ObserveFundedEntry.Linked s p xs len x e lookup d m st a b f) :
    GovernProof.Success (Observe.entry p s) ↔ ObserveAccess.Readable e d m st a 2 ∧
      (Observation.funding e m b ∧ b.account.writable = true) ∧ Rule e lookup m st a f := by
  rw [GovernProof.Success,ObserveFundedEntry.accepted h,← request]
  constructor
  · rintro ⟨r,ev,host⟩
    obtain ⟨admit,fund,yes⟩ := (ObserveFundedEntry.host ..).mp host
    exact ⟨admit,fund,r,ev,yes⟩
  · rintro ⟨admit,fund,r,ev,yes⟩
    exact ⟨r,ev,(ObserveFundedEntry.host ..).mpr ⟨admit,fund,yes⟩⟩

def Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (x : ObserveMarkRoute.Slots)
    (e : Env) (lookup : Derive) (d m st a f : Raw) :=
  ObserveMarkEntry.Linked s p xs len x e lookup d m st a f ∨
    ∃ b, ObserveFundedEntry.Linked s p xs len x e lookup d m st a b f

theorem requires (h : Linked s p xs len x e lookup d m st a f)
    (ok : Observe.entry p s = .ok () t) : Rule e lookup m st a f := by
  rcases h with h|⟨b,h⟩
  · exact ((plain h).mp ⟨t,ok⟩).2
  · exact ((funded h).mp ⟨t,ok⟩).2.2

theorem refused (h : Linked s p xs len x e lookup d m st a f)
    (no : ¬ Rule e lookup m st a f) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s :=
  BankShape.rollback (fun ⟨_,ok⟩ => no (requires h ok))

theorem replay (h : Linked s p xs len x e lookup d m st a f)
    (seen : word a 111 ≠ 0)
    (old : (key a 79 = f.account.key ∧ word f 46 ≤ word a 111) ∨
      (key a 79 ≠ f.account.key ∧ word st 42 ≤ word a 169)) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s := by
  apply refused h
  rintro ⟨_,_,_,src,_⟩
  rcases src seen with ⟨same,lt⟩|⟨diff,lt⟩ <;> rcases old with ⟨eq,le⟩|⟨eq,le⟩
  · exact Nat.not_lt_of_ge (UInt64.le_iff_toNat_le.mp le) (UInt64.lt_iff_toNat_lt.mp lt)
  · exact eq same
  · exact diff eq
  · exact Nat.not_lt_of_ge (UInt64.le_iff_toNat_le.mp le) (UInt64.lt_iff_toNat_lt.mp lt)

theorem exhausted (h : Linked s p xs len x e lookup d m st a f)
    (full : 2^64 ≤ (word a 230).toNat+1) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s :=
  refused h (fun rule => Nat.not_lt_of_ge full rule.2.2.2.2)

end Program.BankRefresh
