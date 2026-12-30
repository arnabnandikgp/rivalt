import BankSetupSearch

namespace Program.BankSetupRent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open OwnerScratch CreateBank CreateSingle
variable {g d sys pid count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open GovernLookup

/- Neither the four address responses nor the caller's identity
checks can change the rent schedule used by System creation. -/
theorem checkedKey {q b n off : Ptr}
    (ok : Govern.checkAddress q pid b n (b+off) s = .ok () t) : t.rent = s.rent := by
  change checkKey b n pid off (AccountView.keyPtr q) s = .ok () t at ok
  rw [checkKey,bind_ok_iff] at ok
  obtain ⟨rc,w,created,rest⟩ := ok
  simp only [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,
    beq_iff_eq,requireKeyEq_ok_iff] at rest
  obtain ⟨v,⟨rfl,rfl⟩,_,rfl⟩ := rest
  obtain ⟨data,_,rfl⟩ := addressResult _ _ _ _ _ _ created
  exact BankSetupSearch.rentBytes ..

theorem authority (ok : Govern.authority g p d pid s = .ok () t) : t.rent = s.rent := by
  rw [GovernRoot.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one,GovernRoot.start,GovernRoot.next,
    requireNonDup_ok_iff,requireSigner_ok_iff,requireKeyEq_ok_iff] at ok
  obtain ⟨v,⟨s1,⟨_,h1⟩,s2,⟨_,h2⟩,cfg⟩,u,look,w,⟨s3,⟨_,h3⟩,dom⟩,last⟩ := ok
  subst s1 s2 s3
  obtain ⟨_,ev⟩ := BankObserved.header cfg
  obtain ⟨_,ew⟩ := BankObserved.header dom
  subst v w
  have one : u.rent = s.rent :=
    checkedKey (t := u) (s := protocolArgs s p) (q := p) (pid := pid) (b := s.stackSp-72) (n := 2) (off := 40) look
  have two : t.rent = u.rent :=
    checkedKey (t := t) (s := domainArgs u d) (q := d) (pid := pid) (b := u.stackSp-88) (n := 3) (off := 56) last
  exact two.trans one

theorem market {m st : Ptr} (ok : Observe.market d m st pid code s = .ok () t) : t.rent = s.rent := by
  rw [ObserveMarket.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,v,both,last⟩ := ok
  change (Govern.record m pid 83 0x9ac6e30037d5bedb >>= fun _ => marketKey m pid) s = _ at first
  rw [bind_ok_iff,OwnerContext.one] at first
  obtain ⟨a0,cfg,look⟩ := first
  obtain ⟨_,ea⟩ := BankObserved.header cfg
  subst a0
  simp only [ObserveMarket.readPair,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at both
  obtain ⟨a,⟨_,eq1⟩,b,check,_,eq2⟩ := both
  subst a v
  obtain ⟨_,eq3⟩ := BankObserved.header check
  subst b
  have one : u.rent = s.rent :=
    checkedKey (t := u) (s := GovernLookup.marketArgs s m) (q := m) (pid := pid) (b := s.stackSp-88) (n := 3) (off := 56) look
  have two : t.rent = u.rent :=
    checkedKey (t := t) (s := ObserveMarket.stateArgs u m st) (q := st) (pid := pid)
      (b := u.stackSp-88) (n := 3) (off := 56) last
  exact two.trans one

theorem schedule {m st : Ptr} (ok : ObserveAccess.authorize g p d m st pid code s = .ok () t) :
    t.rent = s.rent := by
  rw [ObserveAccess.authorize,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,root,mk⟩ := ok
  exact (market mk).trans (authority root)

end Program.BankSetupRent
