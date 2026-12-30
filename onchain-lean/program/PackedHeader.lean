import PackedExplain

namespace Program.PackedHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (header)
open AccountView (dataPtr)
open BankSlot (Slot)
variable {s t u v w : SvmState} {x m pos y z pid count : Ptr} {a b c d sys : Row}
    {rt : StartRule.Runtime} {rest : List Row}

theorem markers (op : PackedStart.headers x m pos y z pid s = .ok () t) :
    s.mem m = ABI.nonDupMarker ∧ s.mem pos = ABI.nonDupMarker ∧
    s.mem y = ABI.nonDupMarker ∧ s.mem z = ABI.nonDupMarker ∧ t = s := by
  simp only [PackedStart.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,loadU32_ok_iff,requireNonDup_ok_iff,Owner.check,
    require_ok_iff,rawLoadU8,SvmStep.ok.injEq] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,u,check,rest⟩ := op
  obtain ⟨ok,rfl⟩ := FirmPermitHeader.marker check
  obtain ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨mark,rfl⟩,v,ip,last⟩ := rest
  obtain ⟨_,rfl⟩ := FirmPermitHeader.marker ip
  grind

structure Slots (s : SvmState) (x m pos y z pid : Ptr) (rt : StartRule.Runtime)
    (a b c d sys : Row) : Prop where
  base : StartHeader.Slots s x m y z pid rt a b d sys
  position : Slot s pos c.raw c.funds
  size : c.raw.data.length < 2^64

theorem checked (q : Slots s x m pos y z pid rt a b c d sys) :
    PackedStart.headers x m pos y z pid s = .ok () t ↔ header rt a b c ∧ t = s := by
  have g := q.base
  have im : MakerHeader.Image s m b.raw :=
    ⟨g.margin.info,Nat.le_trans g.low g.margin.high,g.margin.data,g.size⟩
  have ip : MakerHeader.Image s pos c.raw :=
    ⟨q.position.info,Nat.le_trans g.low q.position.high,q.position.data,q.size⟩
  have ma := FirmPermitHeader.header (size := 1698) (disc := 0x30a1c450c38e1198)
    im g.id (by decide)
  have iso := FirmPermitHeader.header (size := 157) (disc := 0x3e53b672c047a967)
    ip g.id (by decide)
  have count (size : b.raw.data.length = 1698) :
      s.readU32 (dataPtr m+150) ≤ 16 ↔ Wire.read b.raw.data 150 4 ≤ 16 := by
    rw [UInt32.le_iff_toNat_le,← read32 g.margin.data 150 (by omega)]
    rfl
  simp only [PackedStart.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,loadU32_ok_iff,requireNonDup_ok_iff,Owner.check,require_ok_iff,
    rawLoadU8,SvmStep.ok.injEq,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨sign,rfl⟩,_,⟨w,rfl⟩,v,check,rest⟩
    obtain ⟨⟨own,sz,tag⟩,rfl⟩ := (ma _).mp check
    obtain ⟨_,_,⟨rfl,rfl⟩,_,⟨le,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,u,ok,last⟩ := rest
    obtain ⟨is,rfl⟩ := (iso _).mp ok
    obtain ⟨_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,rfl⟩ := last
    exact ⟨⟨⟨g.payer.signer.mp sign,g.payer.writable.mp w,own,sz,tag,(count sz).mp le⟩,is⟩,rfl⟩
  · rintro ⟨⟨⟨sign,w,own,sz,tag,le⟩,is⟩,rfl⟩
    exact ⟨_,⟨g.payer.signer.mpr sign,rfl⟩,_,⟨g.payer.writable.mpr w,rfl⟩,
      _,(ma _).mpr ⟨⟨own,sz,tag⟩,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨(count sz).mpr le,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨q.position.info.marker,rfl⟩,_,(iso _).mpr ⟨is,rfl⟩,
      _,⟨g.dest.info.marker,rfl⟩,_,_,⟨rfl,rfl⟩,g.system.info.marker,rfl⟩

end Program.PackedHeader
