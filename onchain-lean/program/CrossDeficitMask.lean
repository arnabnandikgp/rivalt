import CrossDeficitInput
import PlacementSeekFound
import CollectMask

namespace Program.CrossDeficitMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open BankTable (descriptor)
open GovernInput (Frame)
open StartInput (Input)
open CrossDeficitInput (separate)
variable {s t u : SvmState} {p len ctx bits q n left : Ptr} {ds : List SerializedAccSpec}
  {k : Key} {depth : Nat}

/-- An eight-byte alias in the remaining list is never marked. -/
def originals (ds : List SerializedAccSpec) (bits : Ptr) :=
  ∀ j, bits.toNat.testBit j = true →
    3+j < ds.length ∧ (descriptor ds (3+j)).isDup = false

theorem empty (ds : List SerializedAccSpec) : originals ds 0 := by
  intro j seen
  simp at seen

theorem add (im : BankObserved.Input s p ds len) (fr : Frame s t depth)
    (many : 3 ≤ ds.length) (count : n.toNat = ds.length-3)
    (cap : n.toNat ≤ 64) (target : AccountImage.KeyAt t q k)
    (before : originals ds bits) (nonzero : left ≠ 0)
    (hit : Collect.seek (accPtr p ds 3) q n t = .ok left u) :
    u = t ∧ originals ds (bits ||| (1 <<< (n-left))) := by
  obtain ⟨eq,pos,le,j,idx,mark,_⟩ :=
    PlacementSeekFound.found im fr target count (by omega) nonzero hit
  have diff : (n-left).toNat = n.toNat-left.toNat :=
    UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))
  refine ⟨eq,?_⟩
  intro i seen
  rcases (CollectLookup.shift _ _ (by omega) i).mp seen with prior|rfl
  · exact before _ prior
  · rw [show 3+(n-left).toNat = j by omega]
    exact ⟨by omega,mark⟩

theorem unique (h : Input s p len ds rt (rows b rest))
    (early : separate b) (size : (t.readU64 (ctx+24)).toNat = rest.length)
    (cap : rest.length ≤ 64) (orig : originals ds (t.readU64 (ctx+32)))
    (ok : Collect.finish ctx t = .ok () u) :
    ((rows b rest).map (·.raw.account.key)).Nodup := by
  have width := CrossDeficitInput.countEq h
  have seen := ((CollectMask.checked t ctx (by omega) u).mp ok).1
  apply (CrossDeficitInput.distinct h).mp
  intro j hj
  by_cases lt : j < 3
  · exact CrossDeficitInput.splitSlots h early j lt
  have fresh := (orig (j-3) ((seen _).mpr (by omega))).2
  rwa [Nat.add_sub_of_le (by omega : 3 ≤ j)] at fresh

/-- The repeated lookup of an already visited risk cannot consume any other
remaining account. The mask records exactly the keys used by the portfolio. -/
def tracked (bits : Ptr) (rest : List Row) (keys : List Key) :=
  ∀ j, bits.toNat.testBit j = true ↔
    ∃ r, rest[j]? = some r ∧ r.raw.account.key ∈ keys

theorem complete (size : (s.readU64 (ctx+24)).toNat = rest.length) (cap : rest.length ≤ 64)
    (correspond : tracked (s.readU64 (ctx+32)) rest (used xs)) :
    Collect.finish ctx s = .ok () t ↔
      (rest.map (·.raw.account.key)).all (used xs).contains = true ∧ t = s := by
  rw [CollectMask.checked s ctx (by omega),size,List.all_eq_true]
  refine and_congr_left' ⟨?_,?_⟩
  · intro cover k hk
    obtain ⟨r,hr,rfl⟩ := List.mem_map.mp hk
    obtain ⟨i,lt,rfl⟩ := List.mem_iff_getElem.mp hr
    obtain ⟨x,hx,key⟩ := (correspond i).mp ((cover i).mpr lt)
    rw [List.getElem?_eq_getElem lt] at hx
    simpa only [List.contains_iff_mem,← Option.some.inj hx] using key
  · intro cover j
    rw [correspond]
    constructor
    · rintro ⟨r,atIndex,_⟩
      exact (List.getElem?_eq_some_iff.mp atIndex).choose
    · intro lt
      exact ⟨rest[j],List.getElem?_eq_getElem lt,List.contains_iff_mem.mp
        (cover _ (List.mem_map.mpr ⟨_,List.getElem_mem lt,rfl⟩))⟩

end Program.CrossDeficitMask
