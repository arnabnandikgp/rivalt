import CreateIsoStore

namespace Program.CreateIsoGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage GovernInput GovernCheck

/-! Relate the two address views on an existing parent. The host
looks up a canonical bump and the executable uses the stored bump.
Their agreement at this record is a premise, not a conclusion. -/

def seeds (o a : Raw) := [Creation.seed "margin",asBytes o.account.key,field a 74 4]

def Active (e : Env) (o a : Raw) :=
  Governance.record e a (seeds o a) 1698 [152,17,142,195,80,196,161,48] ∧
    key a 42 = o.account.key ∧ a.account.writable ∧ byte a 82 = 0 ∧ Wire.read a.data 150 4 ≤ 16

structure Margin (w : SvmState) (g ma pid : Ptr) (e : Env) (o a : Raw) : Prop where
  view : OwnerMargin.View w g ma pid e.runtime o a
  dataAccount : a.executable = false
  agrees : Derives e a (seeds o a) (Address.margin w g ma pid)

theorem active {w : SvmState} {g ma pid : Ptr} {e : Env} {o a : Raw}
    (h : Margin w g ma pid e o a) (signer : o.signer) :
    Venue.Owner.margin e.runtime o a = true ↔ Active e o a := by
  have addr : e.derive (seeds o a) = some (a.account.key,byte a 9) ↔
      e.runtime.derive (OwnerAdmission.parentSeed o a) (byte a 9) = some a.account.key := by
    rw [h.view.address];exact h.agrees
  rw [OwnerContract.active_iff]
  simp only [Active,Governance.record,RiskWire.schema,OwnerContract.Active,Bool.and_eq_true,
    beq_iff_eq,h.dataAccount,signer,Bool.not_false,true_and,and_true,addr,OwnerAdmission.parentSeed]
  exact ⟨fun ⟨w,p,s,t,v,l,n,k,d⟩ => ⟨⟨⟨⟨⟨p,s⟩,t⟩,v⟩,d⟩,k,w,l,n⟩,
         fun ⟨⟨⟨⟨⟨p,s⟩,t⟩,v⟩,d⟩,k,w,l,n⟩ => ⟨w,p,s,t,v,l,n,k,d⟩⟩

theorem margin {w : SvmState} {g ma pid : Ptr} {e : Env} {o a : Raw}
    (h : Margin w g ma pid e o a) (signer : o.signer) :
    Spec w (Owner.requireMargin g ma pid 6006 w) 104 (Active e o a) := by
  have exactStep (init : OwnerMargin.Initialized e.runtime o a) :=
    OwnerMargin.prepared h.view init 6006
  constructor
  · constructor
    · rintro ⟨t,ok⟩
      obtain ⟨u,_,_,step⟩ := exactStep (OwnerMargin.initialized h.view signer ok)
      rw [step] at ok
      split at ok
      · exact (active h signer).mp (by assumption)
      · contradiction
    · intro good
      have accepted := (active h signer).mpr good
      obtain ⟨sig,wr,own,_,tag,_,_,n,k,d⟩ := (OwnerContract.active_iff ..).mp accepted
      obtain ⟨t,_,_,step⟩ := exactStep ⟨sig,wr,own,tag,k,d,n⟩
      exact ⟨t,by rw [step,ite_eq_left accepted]⟩
  · intro t ok
    obtain ⟨u,ready,_,step⟩ := exactStep (OwnerMargin.initialized h.view signer ok)
    rw [step] at ok
    split at ok
    · cases ok
      exact ⟨ready.level,ready.above.keep,ready.trace⟩
    · contradiction

def enabled (a m : Raw) := key a 10 = key m 10 ∧ byte a 78 = 0 ∧ byte a 79 = 0

def crossCheck (a m : Ptr) : SolanaM Unit := do
  requireKeyEq (a+10) (m+10) 6004
  SolanaM.require ((← loadU8 a 78) == 0 && (← loadU8 a 79) == 0) 6006

theorem enabled_iff {s t : SvmState} {p q : Ptr} {a m : Raw}
    (im : BytesAt s p a.data) (market : BytesAt s q m.data)
    (ms : a.data.length = 1698) (len : m.data.length = 83) :
    crossCheck p q s = .ok () t ↔ enabled a m ∧ t = s := by
  have eq : readPubkey s (p+10) = readPubkey s (q+10) ↔ key a 10 = key m 10 :=
    AccountImage.keyEq (AccountImage.asKey im 10 (by omega)) (AccountImage.asKey market 10 (by omega))
  have mode : s.mem (p+78) = byte a 78 := AccountImage.asByte im 78 (by omega)
  have status : s.mem (p+79) = byte a 79 := AccountImage.asByte im 79 (by omega)
  simp [crossCheck,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    eq,mode,status,enabled,and_assoc]

def authorize (g ma m pid : Ptr) : SolanaM Unit := do
  Owner.requireMargin g ma pid 6006
  Create.marketRecord m pid
  crossCheck (AccountView.dataPtr ma) (AccountView.dataPtr m)

def Valid (e : Env) (o a r : Raw) := Active e o a ∧ CreateLayoutGuard.Listed e r ∧ enabled a r

structure View (w : SvmState) (g ma m pid : Ptr) (e : Env) (o a r : Raw) : Prop where
  parent : Margin w g ma pid e o a
  market : ∀ t, Owner.requireMargin g ma pid 6006 w = .ok () t →
    CreateLayoutGuard.Market t m pid e r

theorem checked {w : SvmState} {g ma m pid : Ptr} {e : Env} {o a r : Raw}
    (h : View w g ma m pid e o a r) (signer : o.signer) :
    Spec w (authorize g ma m pid w) 192 (Valid e o a r) := by
  have next (t : SvmState) (ok : Owner.requireMargin g ma pid 6006 w = .ok () t)
      (frame : Frame w t 104) :
      Spec t ((Create.marketRecord m pid >>= fun _ =>
        crossCheck (AccountView.dataPtr ma) (AccountView.dataPtr m)) t) 88
        (CreateLayoutGuard.Listed e r ∧ enabled a r) := by
    have mk := h.market t ok
    have last (u : SvmState) (_ : Create.marketRecord m pid t = .ok () u) (f : Frame t u 88) :
        Spec u (crossCheck (AccountView.dataPtr ma) (AccountView.dataPtr m) u) 0 (enabled a r) := by
      apply asSpec
      intro z
      have parent := OwnerScratch.keepInput h.parent.view.margin h.parent.view.aboveM
        (GovernInput.below (GovernInput.compose frame f))
      exact enabled_iff parent (after mk.info f).bytes h.parent.view.size mk.size
    exact combine (CreateLayoutGuard.listed mk) last
  exact combine (margin h.parent signer) next

end Program.CreateIsoGuard
