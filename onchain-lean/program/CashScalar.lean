import CashSPL

namespace Program.CashScalar
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage CashSPL

variable {k : Nat} {s t z : SvmState} {p : Slots} {y : Rows} {r : Runtime} {n : Ptr} {b : Balances} {w : Bool}

theorem prerequisites (done : Finished y n w s.slot b) :
    Ready (balances y) n w ∧ (CashEntry.token (balances y) n w).isSome = true := by
  obtain ⟨move,fees,pool,call,_⟩ := CashEntry.finish_iff.mp done
  have ok := Custody.plan_iff.mpr ⟨move,fees,pool⟩
  change CashEntry.token (balances y) n w = some (b.wallet,b.funds.vault) at call
  simp only [Ready,ok,call,Option.isSome_some,and_self]

theorem components (im : Images s p r y) (ord : Order p) (fr : Frame s t k) (n : Ptr) :
    scalar p n w t = .ok () z ↔ Ready (balances y) n w ∧
      ∃ u, transfer p n w t = .ok () u ∧ endStep p y n w u = .ok () z := by
  have plan := CashProjection.readback im ord.ml fr
  have vault : t.readU64 (AccountView.dataPtr p.v+64) = (balances y).funds.vault :=
    congrArg Custody.State.vault plan
  simp only [scalar,gate,bind_ok_iff,OwnerContext.one,CashPlan.admit,plan]
  constructor
  · rintro ⟨u,⟨ready,rfl⟩,old,v,h,u,move,x,rec,last⟩
    cases h
    rw [vault] at last
    exact ⟨ready,_,move,(bind_ok_iff ..).mpr ⟨(),x,rec,last⟩⟩
  · rintro ⟨ready,u,move,tail⟩
    obtain ⟨_,x,rec,last⟩ := (bind_ok_iff ..).mp tail
    rw [← vault] at last
    exact ⟨_,⟨ready,rfl⟩,_,_,rfl,_,move,x,rec,last⟩

def Rule (s t : SvmState) (p : Slots) (y : Rows) (n : Ptr) (w : Bool) :=
  Ready (balances y) n w →
    FundSpec.Spec t (transfer p n w) ((CashEntry.token (balances y) n w).isSome = true)
      (fun z => ∃ wallet vault, CashEntry.token (balances y) n w = some (wallet,vault) ∧
        Return s z p y n w wallet vault)

theorem applied (im : Images s p r y) (ord : Order p) (fr : Frame s t k)
    (auth : CashAccounts.authorized r (context y)) (tok : Tokens y)
    (step : Rule s t p y n w) :
    FundSpec.Spec t (scalar p n w) (∃ out, Finished y n w s.slot out)
      (fun z => ∃ out, Finished y n w s.slot out ∧ Effect s z p y n w out) := by
  constructor
  · rintro ⟨out,done⟩
    obtain ⟨ready,move⟩ := prerequisites done
    have spec := step ready
    obtain ⟨u,send⟩ := spec.complete move
    obtain ⟨_,_,spl,ret⟩ := (spec.committed send).2
    obtain ⟨z,last⟩ := (CashEffects.tail ret im ord auth tok ready spl).complete ⟨out,done⟩
    exact ⟨z,(components im ord fr n).mpr ⟨ready,u,send,last⟩⟩
  · intro z ok
    obtain ⟨ready,u,send,last⟩ := (components im ord fr n).mp ok
    obtain ⟨_,_,spl,ret⟩ := ((step ready).committed send).2
    exact (CashEffects.tail ret im ord auth tok ready spl).committed last

end Program.CashScalar
