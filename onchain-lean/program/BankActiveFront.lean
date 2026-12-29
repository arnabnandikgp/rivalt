import BankActiveBank

namespace Program.BankActiveFront
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}

theorem form (wire : ValidSerializedInput s p xs len) (ok : Activate.entry p s = .ok () t) :
    xs.length = 14 ∧ 16 ≤ len ∧ s.readU64 (OwnerPair.message p xs) = 0x1882e47b7b8cc2aa := by
  obtain ⟨n,_⟩ := ActivateRoute.shape wire ok
  rw [ActivateRoute.walked wire (by omega),bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,pre,last⟩ := ok
  obtain ⟨_,same⟩ := (ActivateRoute.unique ..).mp pre
  subst u
  have eq : accPtr p xs 14 = afterAccsPtr p xs := by rw [afterAccsPtr,n]
  by_cases width : 16 ≤ len
  · by_cases tag : s.readU64 (OwnerPair.message p xs) = 0x1882e47b7b8cc2aa
    · exact ⟨n,width,tag⟩
    unfold OwnerPair.message at tag
    simp [ActivateRoute.tailRun,n,eq,Bind.bind,SolanaM.bind,
      Input.instructionDataAt,Input.programIdAt,rawLoadU64,Pure.pure,SolanaM.pure,wire.ixLenEq,
      width,Owner.check,SolanaM.require,SolanaM.fail,loadU64,tag] at last
  · simp [ActivateRoute.tailRun,n,eq,Bind.bind,SolanaM.bind,
      Input.instructionDataAt,Input.programIdAt,rawLoadU64,Pure.pure,SolanaM.pure,wire.ixLenEq,
      width,Owner.check,SolanaM.require,SolanaM.fail] at last

theorem gates (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (ok : Activate.entry p s = .ok () t) :
    xs.length = 14 ∧ (message s p xs len).take 8 = ActivateRoute.tag ∧
    ∃ z, ActivateAdmission.check (ActivateRoute.slots p xs len) s = .ok () z := by
  obtain ⟨n,wide,tag⟩ := form wire ok
  have im := (BankLayout.instruction wire low).2.1
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have enough : 16 ≤ (message s p xs len).length := by rw [size];exact UInt64.le_iff_toNat_le.mp wide
  have head : (message s p xs len).take 8 = ActivateRoute.tag :=
    (AccountImage.tagEq im (by omega) _).mp tag
  have call := ((ActivateRoute.route wire wide n im enough head).mp ok).2
  rw [ActivateRoute.execute,bind_ok_iff,OwnerContext.one] at call
  exact ⟨n,head,call.choose,call.choose_spec.1⟩

theorem market (room : 176 ≤ s.stackSp.toNat) (ok : Observe.market d m q pid code s = .ok () t) :
    Checked s m pid 83 ∧ (∃ u, Frame s u 88 ∧ Checked u q pid 51) ∧ Frame s t 176 := by
  rw [ObserveMarket.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,v,pair,last⟩ := ok
  change (Govern.record m pid 83 0x9ac6e30037d5bedb >>= fun _ => marketKey m pid) s = _ at first
  rw [bind_ok_iff,OwnerContext.one] at first
  obtain ⟨_,cfg,look⟩ := first
  obtain ⟨mc,rfl⟩ := BankObserved.header cfg
  have f := BankLookup.market (by omega) look
  simp only [ObserveMarket.readPair,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at pair
  obtain ⟨a,⟨_,eq1⟩,b,check,_,eq2⟩ := pair
  subst a v
  obtain ⟨sc,eq3⟩ := BankObserved.header check
  subst b
  have space : 88 ≤ u.stackSp.toNat := by have := f.level;omega
  obtain ⟨top,args,quiet⟩ := BankScratch.three (q := q) space 0x65746174736d
    (AccountView.dataPtr m+42) 4
  exact ⟨mc,⟨u,f,sc⟩,compose f (BankScratch.finish (q := q) (pid := pid) (count := 3) (off := 56)
    args top (by decide) quiet last)⟩

end Program.BankActiveFront
