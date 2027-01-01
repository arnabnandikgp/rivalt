import CrossDeficitWords

namespace Program.CrossDeficitVector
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

structure Written (s t : SvmState) (p : Ptr) (n : Nat) : Prop where
  frame : ∀ j : Ptr, j.toNat < p.toNat ∨ p.toNat+4*n ≤ j.toNat → t.mem j = s.mem j
  quiet : traceOf t = traceOf s
  level : t.stackSp = s.stackSp

theorem Written.after (a : Written s t p n) (b : Written t u p i) (le : i ≤ n) :
    Written s u p n :=
  ⟨fun j h => (b.frame j (by omega)).trans (a.frame j h),
   b.quiet.trans a.quiet,b.level.trans a.level⟩

theorem Written.read (a : Written s t p n) (room : q.toNat+4 ≤ 2^64)
    (sep : q.toNat+4 ≤ p.toNat ∨ p.toNat+4*n ≤ q.toNat) :
    t.readU32 q = s.readU32 q :=
  MemBytes.readU32_of_mem_eq room (fun j ge lt => a.frame j (by omega))

theorem addr (room : p.toNat+4*i < 2^64) : (ptr p i).toNat = p.toNat+4*i :=
  u64_add_ofNat_toNat_noWrap room

theorem write (s : SvmState) (v : UInt32) (room : p.toNat+4*(i+1) < 2^64) :
    Written s (s.writeU32 (ptr p i) v) p (i+1) := by
  have := addr (p:=p) (i:=i) (by omega)
  have c := FundChunk.small s (ptr p i) v (by omega)
  exact ⟨fun j h => c.frame j (by unfold inSpanNat;omega),c.write.quiet,c.level⟩

theorem last (h : Vector s p (ls++[n])) : (s.readU32 (ptr p ls.length)).toNat = n := by
  apply h.word
  rw [List.getElem?_append_right (by omega),Nat.sub_self]
  rfl

theorem cut (h : Vector s p (ls++[n])) : Vector s p ls := by
  have fit := h.fit
  simp only [List.length_append,List.length_singleton] at fit
  refine ⟨h.low,by omega,fun j x hj => h.word j x ?_⟩
  have lt := (List.getElem?_eq_some_iff.mp hj).choose
  rwa [List.getElem?_append,ite_eq_left lt]

theorem append (h : Vector s p ls) (room : p.toNat+4*(ls.length+1) < 2^64)
    (endWord : (s.readU32 (ptr p ls.length)).toNat = n) : Vector s p (ls++[n]) := by
  refine ⟨h.low,by simpa using room,fun j y item => ?_⟩
  have lt := (List.getElem?_eq_some_iff.mp item).choose
  simp only [List.length_append,List.length_singleton] at lt
  rw [List.getElem?_append] at item
  split at item
  · exact h.word _ _ item
  · have eq : j = ls.length := by omega
    subst j
    simp only [Nat.sub_self,List.getElem?_cons_zero,Option.some.injEq] at item
    exact endWord.trans item

theorem push (h : Vector s p ls) (room : p.toNat+4*(ls.length+1) < 2^64) (v : UInt32) :
    Vector (s.writeU32 (ptr p ls.length) v) p (ls++[v.toNat]) := by
  have endAt := addr (p:=p) (i:=ls.length) (by omega)
  refine append ⟨h.low,h.fit,?_⟩ room (by rw [MemBytes.readU32_writeU32_self])
  intro j y item
  have lt := (List.getElem?_eq_some_iff.mp item).choose
  have pos := addr (p:=p) (i:=j) (by omega)
  have c := FundChunk.small s (ptr p ls.length) v (by omega)
  have eq : (s.writeU32 (ptr p ls.length) v).readU32 (ptr p j) = s.readU32 (ptr p j) :=
    MemBytes.readU32_of_mem_eq (by omega)
      (fun x ge lt => c.frame x (by unfold inSpanNat;omega))
  rw [eq,h.word j y item]

end Program.CrossDeficitVector
