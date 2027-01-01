import TopUpInsuranceHeader

namespace Program.TopUpInsuranceCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots slots resolve)
open BankSlot (Slot)
variable {q : Slots} {r : Row}
open TopUpInsuranceHeader (Images records assetsChecked)
open TopUpInsuranceWire (check route identify move extra)

abbrev Original (s : SvmState) (q : Slots) :=
  s.mem q.domain = ABI.nonDupMarker ∧ s.mem q.market = ABI.nonDupMarker ∧
  s.mem q.ins = ABI.nonDupMarker ∧ s.mem q.mint = ABI.nonDupMarker ∧
  (s.mem q.auth ≠ 0 ∧ s.mem q.auth ≠ 3) ∧
  s.mem q.vault = ABI.nonDupMarker ∧ s.mem q.source = ABI.nonDupMarker ∧
  s.mem q.token = ABI.nonDupMarker

structure Linked (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  canonical : Original s q ↔ distinct b
  input : Original s q → Images s q rt b

theorem prefixChecked :
    TopUpInsurance.fixed q.g q.domain q.market q.ins s = .ok () t ↔
      s.readU8 (q.g+ABI.accIsSignerOffset) ≠ 0 ∧ s.mem q.domain = ABI.nonDupMarker ∧
      s.mem q.market = ABI.nonDupMarker ∧ s.mem q.ins = ABI.nonDupMarker ∧ t = s := by
  simp [TopUpInsurance.fixed,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,and_assoc]
  grind

theorem laterChecked :
    TopUpInsurance.remaining q.mint q.auth q.vault q.source q.token s = .ok () t ↔
      s.mem q.mint = ABI.nonDupMarker ∧ (s.mem q.auth ≠ 0 ∧ s.mem q.auth ≠ 3) ∧
      s.mem q.vault = ABI.nonDupMarker ∧ s.mem q.source = ABI.nonDupMarker ∧
      s.mem q.token = ABI.nonDupMarker ∧ t = s := by
  simp [TopUpInsurance.remaining,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    require_ok_iff,and_assoc]
  grind

theorem checked (h : Linked s q rt b) :
    check q s = .ok () t ↔ distinct b ∧ header rt b ∧ t = s := by
  simp only [TopUpInsuranceWire.check,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,f,_,l,_,r,w⟩
    obtain ⟨sign,d,m,i,rfl⟩ := prefixChecked.mp f
    obtain ⟨y,a,v,o,k,rfl⟩ := laterChecked.mp l
    have orig : Original _ q := ⟨d,m,i,y,a,v,o,k⟩
    have im := h.input orig
    obtain ⟨body,rfl⟩ := (records im.toParents).mp r
    obtain ⟨assets,rfl⟩ := (assetsChecked im.toTokens).mp w
    exact ⟨h.canonical.mp orig,⟨im.g.signer.mp sign,body,assets⟩,rfl⟩
  · rintro ⟨diff,⟨sign,body,assets⟩,rfl⟩
    have orig := h.canonical.mpr diff
    have im := h.input orig
    obtain ⟨d,m,i,y,a,v,o,k⟩ := orig
    exact ⟨_,prefixChecked.mpr ⟨im.g.signer.mpr sign,d,m,i,rfl⟩,
      _,laterChecked.mpr ⟨y,a,v,o,k,rfl⟩,_,(records im.toParents).mpr ⟨body,rfl⟩,
      (assetsChecked im.toTokens).mpr ⟨assets,rfl⟩⟩

theorem routed (h : Linked s q rt b) (count : Ptr) :
    route q n count s = .ok () t ↔
    count = 9 ∧ distinct b ∧ header rt b ∧
      ∃ u, identify q (resolve s q) s = .ok () u ∧ move q n u = .ok () t := by
  have addr : MarketReserves.resolve q.auth q.domain q.market q.ins q.mint s =
      .ok (resolve s q) s := rfl
  rw [route,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,ok,op⟩
    obtain ⟨diff,hd,rfl⟩ := (checked h).mp ok
    rw [SetupDispatch.advance _ addr,bind_ok_iff,OwnerContext.one] at op
    obtain ⟨u,c,body⟩ := op
    split at body
    · next eq => exact ⟨beq_iff_eq.mp eq,diff,hd,u,c,body⟩
    · exact False.elim (extra _ _ _ _ body)
  · rintro ⟨rfl,diff,hd,u,c,body⟩
    refine ⟨_,(checked h).mpr ⟨diff,hd,rfl⟩,?_⟩
    rw [SetupDispatch.advance _ addr,bind_ok_iff,OwnerContext.one]
    exact ⟨u,c,body⟩

end Program.TopUpInsuranceCheck
