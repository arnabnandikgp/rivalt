import CollectView

namespace Program.CollectVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView

/-! Tie the actual address response and both cursor walks to the
complete account image and the updated used-key set. -/
variable {s t : SvmState} {ctx buf count q : Ptr} {xs : List Raw} {used : List Key}
    {k : Key} {x : Raw}

def Agrees (s : SvmState) (ctx buf count : Ptr) (k : Key) :=
  Address.result (CollectCall.call s ctx buf count) (CollectCall.target s) = some k

theorem found (v : View t ctx xs used) (op : derive ctx buf count s = .ok q t)
    (key : AccountImage.KeyAt t q k) (sel : RiskWire.lookup xs k = some x) :
    ∃ addr u, Collect.lookup ctx buf count s = .ok addr u ∧
      Image (input u) addr x ∧ View u ctx xs (k :: used) ∧ Effect t u ctx 0 := by
  obtain ⟨left,hit,le,post⟩ := search xs key (entries v.tab) v.size
  rw [sel] at post
  obtain ⟨nz,item,addr,entry,skip⟩ := post
  let n := t.readU64 (ctx+24)
  let i := n-left
  let u := mark t ctx i
  have size := v.size
  have cap := v.cap
  have index : i.toNat < 64 := by
    unfold i n
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le)]
    omega
  have change : Effect t u ctx 0 := CollectView.marked v i
  have stable := change.above v.lo v.hi
  have atAddr : Image (input t) addr x := by
    obtain ⟨a,run,image⟩ := CollectTable.read v.tab item
    rw [skip t (fun _ _ => rfl)] at run
    cases run
    exact image
  refine ⟨addr,u,?_,moved stable atAddr,?_,change⟩
  · have z : left ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at nz;omega
    rw [CollectLookup.after op,CollectLookup.selected hit rfl rfl le,ite_eq_right z]
    have check : inputAddr addr 331 u = .ok addr u :=
      inputAddr_ok (room := 331) entry.low entry.high _
    exact (bindStep (skip u stable) (fun acc => inputAddr acc 331)).trans check
  · have ref := RiskWire.lookup_bound sel
    apply transport v change
    · rw [← ref.2]
      exact CollectTracked.add v.distinct v.tracked item (bit t ctx i index)
    · intro a ha
      rcases List.mem_cons.mp ha with rfl | prior
      · exact ⟨x,ref⟩
      · exact v.known a prior

theorem visit (v : View s ctx xs used) (room : 40 ≤ s.stackSp.toNat)
    (addr : Agrees s ctx buf count k) (sel : RiskWire.lookup xs k = some x) :
    ∃ p u, Collect.lookup ctx buf count s = .ok p u ∧ Image (input u) p x ∧
      View u ctx xs (k :: used) ∧ Effect s u ctx 40 := by
  obtain ⟨t,op,key,fr⟩ := CollectCall.returned room addr
  obtain ⟨p,u,ok,im,next,effect⟩ := found (CollectView.advance v fr) op key sel
  exact ⟨p,u,ok,im,next,chain (same fr ctx) effect⟩

theorem missing (v : View s ctx xs used) (room : 40 ≤ s.stackSp.toNat)
    (addr : Agrees s ctx buf count k) (sel : RiskWire.lookup xs k = none) :
    ∃ u, Collect.lookup ctx buf count s = .err 6027 u ∧ Frame s u 40 := by
  obtain ⟨t,op,key,fr⟩ := CollectCall.returned room addr
  have w := CollectView.advance v fr
  have hi := w.hi
  have result := CollectLookup.lookup op
    (show Readable t ctx _ xs k from ⟨key,entries w.tab,w.size,w.cap,by omega⟩)
  rw [sel] at result
  exact ⟨_,result,fr⟩

end Program.CollectVisit
