import CollectNet
import CollectPosition

namespace Program.CollectSettle
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts CollectStores CollectCredits CollectPending CollectNet

/-! For an admitted position and a bounded funding index, settlement
accepts exactly when the new funding amount is within the coefficient
bound. All surviving credits and the debit come from the same row. -/
def finish (slot r p : Ptr) : SolanaM Unit := do
  Collect.coefficient (p+16)
  Wide.add p (slot+44) (p+16)
  distribute slot r p

theorem split (slot a r n : Ptr) (neg : Bool) :
    Collect.settle slot a r n neg = (do
      mark r a n neg
      let p ← stackAlloc 32
      compute p slot r
      finish slot r p : SolanaM Unit) := by
  cases neg <;> simp only [Collect.settle,mark,compute,finish,CollectCredits.distribute,loss,gain,
    GovernRole.assoc,Bool.false_eq_true,ite_false,ite_true,CreateInvoke.pureBind]

variable {s : SvmState} {slot a r n : Ptr} {neg : Bool} {x : Row}

theorem checked (h : Inputs s slot a r n neg x) :
    FundSpec.Spec s (Collect.settle slot a r n neg) (within (pending x) coefficientLimit = true)
      (fun z => CollectNet.Output s z r x) := by
  rw [split]
  obtain ⟨t,head,e⟩ := checkpoint h
  let p := t.stackSp-32
  have level : p.toNat+32 = s.stackSp.toNat := by
    have room := h.space.room
    unfold p
    rw [e.level,UInt64.toNat_sub_of_le s.stackSp 32 (UInt64.le_iff_toNat_le.mpr room),
      show (32:Ptr).toNat = 32 by rfl]
    omega
  have alloc : stackAlloc 32 t = .ok p {t with stackSp := p} := rfl
  obtain ⟨u,second,f⟩ := funding h e level
  have tmp := stage h e level f
  obtain ⟨v,add,values,sum⟩ := total tmp
  obtain ⟨z,done,rec⟩ := CollectCredits.run values
  have post := output h.space e level f sum rec
  apply FundSpec.skip head
  apply FundSpec.loadThen alloc
  apply FundSpec.skip second
  have iff (w : SvmState) : finish slot r p u = .ok () w ↔
      within (pending x) coefficientLimit = true ∧ w = z := by
    rw [finish,bind_ok_iff,OwnerContext.one]
    constructor
    · rintro ⟨y,first,next⟩
      obtain ⟨ok,rfl⟩ := (gate tmp _).mp first
      rw [bind_ok_iff,OwnerContext.one] at next
      obtain ⟨y,one,last⟩ := next
      rw [add] at one
      cases one
      rw [done] at last
      cases last
      exact ⟨ok,rfl⟩
    · rintro ⟨ok,rfl⟩
      exact ⟨_,(gate tmp _).mpr ⟨ok,rfl⟩,(bind_ok_iff ..).mpr ⟨(),_,add,done⟩⟩
  refine ⟨fun ok => ⟨_,(iff _).mpr ⟨ok,rfl⟩⟩,?_⟩
  intro w op
  obtain ⟨ok,rfl⟩ := (iff _).mp op
  exact ⟨ok,post⟩

end Program.CollectSettle
