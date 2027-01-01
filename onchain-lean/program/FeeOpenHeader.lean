import FeeOpenRoute

namespace Program.FeeOpenHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (header)
open StartRule (distinct)
open StartHeader (Slots)
variable {s t : SvmState} {x m y z pid p len : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {xs : List SerializedAccSpec} {rest : List Row}

theorem marker (ok : FeeOpen.listing m pid s = .ok () t) :
    s.mem m = ABI.nonDupMarker ∧ t = s := by
  simp [FeeOpen.listing,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,Owner.check,
    require_ok_iff,and_assoc] at ok
  grind

theorem listing (im : MakerHeader.Image s m b.raw)
    (id : Address.Stored s pid rt.env.program) (t : SvmState) :
    FeeOpen.listing m pid s = .ok () t ↔
      MakerHeader.Valid b.raw rt.env.program 83 0x9ac6e30037d5bedb ∧ t = s := by
  rw [← MakerHeader.record im id (by decide) t]
  have width (n : Ptr) (large : 83 ≤ n) : 8 ≤ n :=
    UInt64.le_trans (by decide) large
  simp [FeeOpen.listing,MakerPublish.record,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,
    Owner.check,require_ok_iff,and_assoc]
  grind

theorem markers (op : FeeOpen.headers x m y z pid s = .ok () t) :
    s.mem m = ABI.nonDupMarker ∧ s.mem y = ABI.nonDupMarker ∧
    s.mem z = ABI.nonDupMarker ∧ t = s := by
  simp only [FeeOpen.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,u,check,rest⟩ := op
  obtain ⟨ok,rfl⟩ := marker check
  grind

theorem checked (q : Slots s x m y z pid rt a b d sys) :
    FeeOpen.headers x m y z pid s = .ok () t ↔ header rt a b ∧ t = s := by
  have im : MakerHeader.Image s m b.raw :=
    ⟨q.margin.info,Nat.le_trans q.low q.margin.high,q.margin.data,q.size⟩
  have h := listing (b:=b) (rt:=rt) im q.id
  simp only [FeeOpen.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,rawLoadU8,SvmStep.ok.injEq,header]
  constructor
  · rintro ⟨_,⟨sign,rfl⟩,_,⟨w,rfl⟩,v,check,rest⟩
    obtain ⟨⟨own,sz,tag⟩,rfl⟩ := (h _).mp check
    obtain ⟨_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,rfl⟩ := rest
    exact ⟨⟨q.payer.signer.mp sign,q.payer.writable.mp w,own,sz,tag⟩,rfl⟩
  · rintro ⟨⟨sign,w,own,sz,tag⟩,rfl⟩
    exact ⟨_,⟨q.payer.signer.mpr sign,rfl⟩,_,⟨q.payer.writable.mpr w,rfl⟩,
      _,(h _).mpr ⟨⟨own,sz,tag⟩,rfl⟩,_,⟨q.dest.info.marker,rfl⟩,
      _,_,⟨rfl,rfl⟩,q.system.info.marker,rfl⟩

theorem check (q : StartInput.Input s p len xs rt (a::b::d::sys::rest)) :
    FeeOpenRoute.headers p len xs s = .ok () t ↔ distinct a b d sys ∧ header rt a b ∧ t = s := by
  constructor
  · intro op
    have sz := StartInput.many q
    obtain ⟨market,dst,sy,_⟩ := markers op
    have diff := (StartInput.separate q).mp ⟨StartInput.first q,
      BankDescriptor.original q.bank (by omega) (BankObserved.initial s) market,
      BankDescriptor.original q.bank (by omega) (BankObserved.initial s) dst,
      BankDescriptor.original q.bank (by omega) (BankObserved.initial s) sy⟩
    exact ⟨diff,(checked (StartInput.slots q diff)).mp op⟩
  · rintro ⟨diff,h⟩
    exact (checked (StartInput.slots q diff)).mpr h

end Program.FeeOpenHeader
