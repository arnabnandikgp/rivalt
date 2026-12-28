import CollectMask
import CollectLookup

namespace Program.CollectTracked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch
open CollectLookup CollectMask

/-! Match the bit updates to the reference list of used keys. A
second visit to an account has the same effect on membership. -/
variable {xs : List Raw} {used : List Key} {old bits : Ptr} {x : Raw} {i : Nat}
    {s t : SvmState} {ctx seeds count q : Ptr} {k : Key}

theorem empty (xs : List Raw) : Tracked 0 xs [] := by
  intro j
  simp

theorem add (unique : (xs.map (·.account.key)).Nodup) (prev : Tracked old xs used)
    (atIndex : xs[i]? = some x)
    (mark : ∀ j, bits.toNat.testBit j = true ↔ old.toNat.testBit j ∨ j = i) :
    Tracked bits xs (x.account.key :: used) := by
  intro j
  rw [mark,prev]
  constructor
  · rintro (⟨y,found,mem⟩ | rfl)
    · exact ⟨y,found,List.mem_cons_of_mem _ mem⟩
    · exact ⟨x,atIndex,List.mem_cons_self⟩
  · rintro ⟨y,found,mem⟩
    rcases List.mem_cons.mp mem with eq | prior
    · right
      have a : (xs.map (·.account.key))[i]? = some x.account.key := by
        rw [List.getElem?_map,atIndex]; rfl
      have b : (xs.map (·.account.key))[j]? = some x.account.key := by
        rw [List.getElem?_map,found,← eq]; rfl
      obtain ⟨_,hi⟩ := List.getElem?_eq_some_iff.mp a
      obtain ⟨_,hj⟩ := List.getElem?_eq_some_iff.mp b
      exact unique.getElem_inj.mp (hj.trans hi.symm)
    · exact .inl ⟨y,found,prior⟩

theorem visit (found : derive ctx seeds count s = .ok q t)
    (h : Readable t ctx q xs k) (selected : RiskWire.lookup xs k = some x)
    (unique : (xs.map (·.account.key)).Nodup) (prev : Tracked (t.readU64 (ctx+32)) xs used) :
    ∃ addr u, Collect.lookup ctx seeds count s = .ok addr u ∧ Entry t addr x ∧
      Tracked (u.readU64 (ctx+32)) xs (k :: used) ∧ Stable t u := by
  have success := CollectLookup.lookup found h
  rw [selected] at success
  obtain ⟨i,addr,_,item,entry,ok,marked⟩ := success
  refine ⟨addr,_,ok,entry,?_,stable t i h.below⟩
  rw [← (RiskWire.lookup_bound selected).2]
  exact add unique prev item marked

end Program.CollectTracked
