import CrossDeficitInsert

namespace Program.CrossDeficitTable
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
open CrossDeficitWords (Vector ptr)
variable {s t u : SvmState} {p q : Ptr} {ls : List Nat} {v : UInt32} {i n : Nat}
open CrossDeficitPlan (addMarket)
open CrossDeficitVector (Written addr)
open CrossDeficitWords (zero less)
open CrossDeficitHold (shift)
open CollectSequence (bind)
variable {count fuel : Ptr}

open CrossDeficitInsert (Table)

theorem initial (im : BytesAt s p b.s.raw.data) (low : 0x400000000 ≤ p.toNat)
    (fit : p.toNat+b.s.raw.data.length < 2^64)
    (len : 103+4*prior b ≤ b.s.raw.data.length) : Table s (p+99) (held b) := by
  have count := CrossDeficitScope.priorCount b
  have start : (p+99).toNat = p.toNat+99 := u64_add_ofNat_toNat_noWrap (k:=99) (by omega)
  have pos : (p+99+4).toNat = (p+99).toNat+4 :=
    u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  refine ⟨?_,⟨by omega,by omega,?_⟩,by omega⟩
  · rw [count]
    exact read32 im 99 (by omega)
  · intro j y item
    obtain ⟨lt,eq⟩ := List.getElem?_eq_some_iff.mp item
    rw [← eq]
    simp only [held,List.getElem_map,List.getElem_range]
    have loc : ptr (p+99+4) j = p + UInt64.ofNat (103+4*j) := by
      rw [ptr,UInt64.ofNat_add,← UInt64.add_assoc,UInt64.add_assoc p 99 4]
      rfl
    rw [loc]
    exact read32 im (103+4*j) (by omega)

def encoded (ls : List Nat) := encode 4 ls.length ++ ls.flatMap (encode 4)

theorem widthHeld (ls : List Nat) : (ls.flatMap (encode 4)).length = 4*ls.length := by
  induction ls with
  | nil => rfl
  | cons a l ih => simp only [List.flatMap_cons,List.length_append,width,ih,List.length_cons];omega

theorem image (h : Table s p ls) (room : p.toNat+4*(ls.length+1) < 2^64) :
    BytesAt s p (encoded ls) := by
  refine ⟨by rw [encoded,List.length_append,width,widthHeld];omega,?_⟩
  refine Output.join (width ..) (Output.word32 h.size) ?_
  change Output.Span s (p+4) ((ls.map (encode 4)).flatten)
  refine Output.blocks (n:=4) ?_ ?_
  · intro a ha
    obtain ⟨j,_,rfl⟩ := List.mem_map.mp ha
    exact width ..
  · intro j lt
    rw [List.getElem_map]
    apply Output.word32
    exact h.vector.word _ _ (List.getElem?_eq_getElem _)

theorem membership (h : Table s p ls) (cap : ls.length ≤ 16) (v : UInt32) :
    CrossDeficitHold.contains (p+4) (s.readU32 p).toUInt64 v.toUInt64 16 s =
      .ok (if v.toNat ∈ ls then 1 else 0) s := by
  have size : (s.readU32 p).toUInt64.toNat = ls.length := by rw [UInt32.toNat_toUInt64,h.size]
  rw [CrossDeficitWords.contains h.vector size (by rw [size];exact cap),
    UInt32.toNat_toUInt64]

theorem full (h : Table s p ls) (cap : 16 ≤ ls.length) (v : UInt32) :
    CrossDeficitHold.insert p v s = .err 6042 s := by
  have denied : SolanaM.require (decide (s.readU32 p < 16)) 6042 s = .err 6042 s := by
    have no : ¬s.readU32 p < 16 := by
      rw [UInt32.lt_iff_toNat_lt,h.size]
      exact Nat.not_lt_of_le cap
    simp only [no,decide_false]
    rfl
  rw [CrossDeficitHold.insert,bind (RouteRule.intLoad ..),UInt64.add_zero,
    CollectSequence.refused denied]

end Program.CrossDeficitTable
