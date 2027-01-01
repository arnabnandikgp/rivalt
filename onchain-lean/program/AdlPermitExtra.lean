import AdlPermitRemaining
import BankActiveProbe

namespace Program.AdlPermitExtra
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open CollectSequence (bind)
variable {n a : Ptr} {flag : Bool}

theorem unchanged {s t : SvmState} {a n : Ptr} (step : AdlPermit.extra a n s = .ok () t) : t = s := by
  rw [AdlPermit.extra] at step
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

def parse (q : Slots) (n : Ptr) : SolanaM Bool := do
  let flag ← AdlPermit.decode q.ix q.len
  SolanaM.require (n <= 64) 6011
  AdlPermit.extra q.first n
  return flag

theorem parsed (ix : BytesAt s q.ix msg) (len : msg.length = q.len.toNat)
    (op : parse q n s = .ok flag t) : form msg ∧ flag = named msg ∧ t = s := by
  obtain ⟨x,u,first,tail⟩ := (bind_ok_iff ..).mp op
  obtain ⟨ready,rfl,rfl⟩ := (AdlPermitScope.parse ix len).mp first
  obtain ⟨⟨⟩,v,next,go⟩ := (bind_ok_iff ..).mp tail
  obtain ⟨_,rfl⟩ := (require_ok_iff ..).mp next
  obtain ⟨⟨⟩,w,extra,last⟩ := (bind_ok_iff ..).mp go
  have eq := unchanged extra
  subst w
  exact ⟨ready,(pure_ok_iff ..).mp last⟩

theorem exactOne (marker : s.mem a = ABI.nonDupMarker) : AdlPermit.extra a 1 s = .ok () s := by
  let size := s.readU64 (a+ABI.accDataLenOffset)
  let cursor := a + ((size + ABI.accStrideRoundAdd) &&& ABI.align8Mask)
  have read : rawLoadU8 a s = .ok ABI.nonDupMarker s := by
    simp only [rawLoadU8,SvmState.readU8,marker]
  have next : AccountView.nextCursor a s = .ok cursor s := by
    rw [AccountView.nextCursor,bind read];rfl
  rw [AdlPermit.extra,dite_eq_right (by decide),bind read,
    bind (show SolanaM.require (ABI.nonDupMarker != 0 && ABI.nonDupMarker != 11) 2040 s = .ok () s by rfl),
    bind (show SolanaM.require (ABI.nonDupMarker < 13 || ABI.nonDupMarker == ABI.nonDupMarker) 6008 s =
      .ok () s by rfl),bind next,AdlPermit.extra,dite_eq_left (by decide)]
  rfl

theorem complete (ix : BytesAt s q.ix msg) (len : msg.length = q.len.toNat)
    (ready : form msg) (short : rest.length ≤ 1) (exactRows : AdlPermitWitnessed.Exact s q.first rest) :
    parse q (UInt64.ofNat rest.length) s = .ok (named msg) s := by
  rw [parse,bind ((AdlPermitScope.parse ix len).mpr ⟨ready,rfl,rfl⟩)]
  cases rest with
  | nil =>
    rw [bind (show SolanaM.require (UInt64.ofNat ([] : List Row).length ≤ 64) 6011 s = .ok () s by rfl),
      AdlPermit.extra,dite_eq_left (by decide)]
    rfl
  | cons a tail =>
    have empty : tail = [] := by simpa using short
    subst tail
    have marker := exactRows.resolve_left (by simp)
    refine (bind_ok_iff ..).mpr ⟨(),s,rfl,?_⟩
    exact (bind_ok_iff ..).mpr ⟨(),s,exactOne marker,rfl⟩

theorem small {ip l r : Raw} (yes : AdlPermitExposure.witnessed rt ip l r rest = true) :
    rest.length ≤ 1 := by
  match rest with
  | [] => decide
  | [_] => simp
  | _::_::_ => contradiction

end Program.AdlPermitExtra
