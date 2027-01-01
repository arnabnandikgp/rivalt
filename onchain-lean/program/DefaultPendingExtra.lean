import DefaultPendingLive
import BankActiveProbe

namespace Program.DefaultPendingExtra
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open CollectSequence (bind)
variable {n a : Ptr}
open AdlPermitWitnessed (Exact)

theorem unchanged {s t : SvmState} {a n : Ptr} (step : DefaultPending.extra a n s = .ok () t) : t = s := by
  rw [DefaultPending.extra] at step
  by_cases zero : n = 0
  · rw [dite_eq_left zero] at step
    exact ((pure_ok_iff ..).mp step).2
  · rw [dite_eq_right zero,bind (show rawLoadU8 a s = .ok (s.readU8 a) s by rfl)] at step
    obtain ⟨⟨⟩,u,first,tail⟩ := (bind_ok_iff ..).mp step
    have eq1 := ((require_ok_iff ..).mp first).2
    subst u
    obtain ⟨⟨⟩,v,next,go⟩ := (bind_ok_iff ..).mp tail
    have eq2 := ((require_ok_iff ..).mp next).2
    subst v
    obtain ⟨c,w,cur,last⟩ := (bind_ok_iff ..).mp go
    have eq := BankActiveProbe.cursor a s
    change AccountView.nextCursor a s = .ok c w at cur
    rw [cur] at eq
    exact (unchanged (a:=c) (n:=n-1) (s:=w) last).trans eq
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => zero (UInt64.toNat_inj.mp (by rw [e];rfl))
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

def parse (q : Slots) (n : Ptr) : SolanaM Unit := do
  SolanaM.require (n <= 64) 6011
  DefaultPending.extra q.first n

theorem parsed (op : parse q n s = .ok () t) : t = s := by
  obtain ⟨⟨⟩,u,test,last⟩ := (bind_ok_iff ..).mp op
  obtain ⟨_,rfl⟩ := (require_ok_iff ..).mp test
  exact unchanged last

theorem exactOne (marker : s.mem a = ABI.nonDupMarker) : DefaultPending.extra a 1 s = .ok () s := by
  let size := s.readU64 (a+ABI.accDataLenOffset)
  let cursor := a + ((size + ABI.accStrideRoundAdd) &&& ABI.align8Mask)
  have read : rawLoadU8 a s = .ok ABI.nonDupMarker s := by
    simp only [rawLoadU8,SvmState.readU8,marker]
  have next : AccountView.nextCursor a s = .ok cursor s := by
    rw [AccountView.nextCursor,bind read];rfl
  rw [DefaultPending.extra,dite_eq_right (by decide),bind read,
    bind (show SolanaM.require (ABI.nonDupMarker != 0 && ABI.nonDupMarker != 4 && ABI.nonDupMarker != 9) 2040 s = .ok () s by rfl),
    bind (show SolanaM.require (ABI.nonDupMarker < 11 || ABI.nonDupMarker == ABI.nonDupMarker) 6008 s =
      .ok () s by rfl),bind next,DefaultPending.extra,dite_eq_left (by decide)]
  rfl

theorem complete (short : rest.length ≤ 1) (exactRows : Exact s q.first rest) :
    parse q (UInt64.ofNat rest.length) s = .ok () s := by
  cases rest with
  | nil =>
    rw [parse,bind (show SolanaM.require (UInt64.ofNat ([] : List Row).length ≤ 64) 6011 s = .ok () s by rfl),
      DefaultPending.extra,dite_eq_left (by decide)]
    rfl
  | cons a tail =>
    have empty : tail = [] := by simpa using short
    subst tail
    have marker := exactRows.resolve_left (by simp)
    exact (bind_ok_iff ..).mpr ⟨(),s,rfl,exactOne marker⟩

theorem small {ip l r : Raw} (yes : DefaultPendingWitnessed.prior rt ip l r rest = true) :
    rest.length ≤ 1 := by
  match rest with
  | [] => decide
  | [_] => simp
  | _::_::_ => contradiction

end Program.DefaultPendingExtra
