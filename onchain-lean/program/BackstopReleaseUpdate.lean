import BackstopReleasePrepare

namespace Program.BackstopReleaseUpdate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open LaneEndWire (set)
open LaneEndFrame (At)
open LaneEndCounter (fits next fail)
open StoreImage (Updated)
open LaneEndField (len same)
open CollectSequence (bind)
variable {x a b c : Ptr} {ma cap ip budget r r' : Raw} {i j : Nat} {op : SolanaM Unit}

/-- A single record operation either makes its exact same-size update
or returns Arithmetic with no additional event. -/
def Result (s : SvmState) (p : Ptr) (r r' : Raw) (op : SolanaM Unit) (ok : Prop) :=
  (ok ∧ ∃ t, op s = .ok () t ∧ Updated s t p r'.data ∧ r'.data.length = r.data.length) ∨
  (¬ok ∧ ∃ t, op s = .err 6010 t ∧ traceOf t = traceOf s)

theorem revise {first : SolanaM Unit} (run : first s = .ok () t)
    (raw : Updated s t p r'.data) (length : r'.data.length = r.data.length)
    (fitsAt : i+8 ≤ r.data.length) (prior : read r'.data i 8 = read r.data i 8) :
    Result s p r (set r' i 8 (read r.data i 8+1))
      (first >>= fun _ => Owner.bump p (UInt64.ofNat i)) (fits r i) := by
  have im : At t p r.data.length r' := ⟨raw.data,length⟩
  have ready : fits r' i ↔ fits r i := by rw [fits,fits,prior]
  unfold Result
  rw [bind run,←prior]
  rcases LaneEndCounter.bump im fitsAt with ⟨ok,u,step,post⟩|⟨no,err⟩
  · have size := LaneEndCounter.size im fitsAt
    exact .inl ⟨ready.mp ok,u,step,StoreImage.compose raw post (length.trans size.symm),size⟩
  · exact .inr ⟨mt ready.mpr no,t,err,raw.quiet⟩

def flag (p : Ptr) (i j : Nat) (v : UInt8) : SolanaM Unit := do
  storeU8 p (UInt64.ofNat i) v
  Owner.bump p (UInt64.ofNat j)

theorem flagged (im : BytesAt s p r.data) (v : UInt8) (apart : i+1 ≤ j) (fitsAt : j+8 ≤ r.data.length) :
    Result s p r (set (set r i 1 v.toNat) j 8 (read r.data j 8+1)) (flag p i j v) (fits r j) := by
  obtain ⟨change,size⟩ := LaneEndChoice.byteStep (i:=i) (x:=r) (n:=r.data.length)
    ⟨im,rfl⟩ (by omega) v
  exact revise (first:=storeU8 p (UInt64.ofNat i) v) rfl change size fitsAt
    (same (by omega) (.inr apart))

def reduceChildren (p : Ptr) : SolanaM Unit := do
  let children ← loadU16 p 99
  SolanaM.require (children > 0) 6010
  storeU16 p 99 (children-1)
  Owner.bump p 101

def fewer (ma : Raw) := set (set ma 99 2 (read ma.data 99 2 - 1)) 101 8 (read ma.data 101 8+1)

theorem children (im : BytesAt s p ma.data) (wide : 109 ≤ ma.data.length) :
    Result s p ma (fewer ma) (reduceChildren p) (0 < read ma.data 99 2 ∧ fits ma 101) := by
  let v := s.readU16 (p+99)
  have value : v.toNat = read ma.data 99 2 := OwnerRead.read16 im 99 (by omega)
  have eq : v > 0 ↔ 0 < read ma.data 99 2 := by rw [gt_iff_lt,UInt16.lt_iff_toNat_lt,value,UInt16.toNat_zero]
  by_cases yes : 0 < read ma.data 99 2
  · have new : (v-1).toNat = read ma.data 99 2-1 := by
      rw [UInt16.toNat_sub_of_le,value,show (1:UInt16).toNat=1 by rfl]
      rw [UInt16.le_iff_toNat_le,value,show (1:UInt16).toNat=1 by rfl];omega
    have write := OwnerDual.half im 99 (v-1) (by omega)
    rw [new] at write
    have run : reduceChildren p s = (do storeU16 p 99 (v-1);Owner.bump p 101) s := by
      have load : loadU16 p 99 s = .ok v s := rfl
      rw [reduceChildren,bind load,decide_eq_true (eq.mpr yes)];rfl
    rw [and_iff_right yes]
    unfold Result
    rw [run]
    exact revise (r':=set ma 99 2 (read ma.data 99 2 - 1)) (first:=storeU16 p 99 (v-1))
      rfl write (len (by omega)) (by omega) (same (by omega) (.inr (by decide)))
  · have load : loadU16 p 99 s = .ok v s := rfl
    refine .inr ⟨mt And.left yes,s,?_,rfl⟩
    rw [reduceChildren,bind load,decide_eq_false (mt eq.mp yes)];rfl

end Program.BackstopReleaseUpdate
