import CrossDeficitShift
import CrossDeficitScope

namespace Program.CrossDeficitInsert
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

structure Table (s : SvmState) (p : Ptr) (ls : List Nat) : Prop where
  size : (s.readU32 p).toNat = ls.length
  vector : Vector s (p+4) ls
  low : 0x400000000 ≤ p.toNat

theorem frame (v : UInt32) (h : Vector t (p+4) (addMarket v.toNat ls))
    (changed : Written s t (p+4) (ls.length+1))
    (low : 0x400000000 ≤ p.toNat) (room : p.toNat+4*(ls.length+2) < 2^64)
    (size : (s.readU32 p).toNat = ls.length) (cap : ls.length < 16) :
    let u := t.writeU32 p (s.readU32 p + 1)
    Table u p (addMarket v.toNat ls) ∧ Written s u p (ls.length+2) := by
  have next : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have c := FundChunk.small t p (s.readU32 p + 1) (by omega)
  refine ⟨⟨?_,⟨h.low,h.fit,?_⟩,low⟩,?_⟩
  · rw [MemBytes.readU32_writeU32_self,UInt32.toNat_add,UInt32.toNat_one,size,
      CrossDeficitHolds.length,Nat.mod_eq_of_lt (by omega)]
  · intro j y item
    have lt := (List.getElem?_eq_some_iff.mp item).choose
    rw [CrossDeficitHolds.length] at lt
    have loc := addr (p:=p+4) (i:=j) (by omega)
    have eq : (t.writeU32 p (s.readU32 p + 1)).readU32 (ptr (p+4) j) = t.readU32 (ptr (p+4) j) :=
      MemBytes.readU32_of_mem_eq (by omega)
        (fun x ge lt => c.frame x (by unfold inSpanNat;omega))
    rw [eq,h.word j y item]
  · exact ⟨fun j outside => (c.frame j (by unfold inSpanNat;omega)).trans
      (changed.frame j (by omega)),c.write.quiet.trans changed.quiet,c.level.trans changed.level⟩

theorem added (h : Table s p ls) (room : p.toNat+4*(ls.length+2) < 2^64)
    (cap : ls.length < 16) (order : ls.Pairwise (· < ·)) (new : v.toNat ∉ ls) :
    ∃ u, CrossDeficitHold.insert p v s = .ok () u ∧
      Table u p (addMarket v.toNat ls) ∧ Written s u p (ls.length+2) := by
  have next : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have size : (s.readU32 p).toUInt64.toNat = ls.length := by
    rw [UInt32.toNat_toUInt64,h.size]
  obtain ⟨i,t,move,le,out,change⟩ := CrossDeficitShift.shifted (fuel:=16) h.vector size
    (by rw [size];exact Nat.le_of_lt cap) (by omega) order new
  have place := addr (p:=p+4) (i:=i.toNat) (by omega)
  rw [← CrossDeficitShiftStep.elem] at place
  have lo := h.low
  have valid : inputAddr (p+4+4*i) 4 t = .ok (p+4+4*i) t :=
    inputAddr_ok (room:=4) (by omega) (by change (p+4+4*i).toNat+4 < 2^64;omega) _
  have allowed : SolanaM.require (decide (s.readU32 p < 16)) 6042 s = .ok () s := by
    rw [require_ok_iff]
    simp only [decide_eq_true_eq,UInt32.lt_iff_toNat_lt,h.size]
    exact ⟨cap,trivial⟩
  have put (s : SvmState) (p : Ptr) (x : UInt32) :
      storeU32 p 0 x s = .ok () (s.writeU32 p x) := by
    simp only [storeU32,rawStoreU32,UInt64.add_zero]
  refine ⟨_,?_,frame v out change h.low room h.size cap⟩
  rw [CrossDeficitHold.insert,bind (RouteRule.intLoad ..),UInt64.add_zero,bind allowed,bind move,
    bind valid,bind (put ..),put]

end Program.CrossDeficitInsert
