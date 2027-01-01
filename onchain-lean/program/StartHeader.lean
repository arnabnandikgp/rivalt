import StartEffect
import FirmPermitHeader

namespace Program.StartHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (header)
open AccountView (dataPtr)
open BankSlot (Slot)
variable {s t u : SvmState} {x m y pid : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {z h : Ptr}
    {v w : SvmState} {count : Ptr} {rest : List Row}

theorem markers (op : OrderStart.headers x m y z pid s = .ok () t) :
    s.mem m = ABI.nonDupMarker ∧ s.mem y = ABI.nonDupMarker ∧
    s.mem z = ABI.nonDupMarker ∧ t = s := by
  simp only [OrderStart.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,loadU32_ok_iff,requireNonDup_ok_iff,Owner.check,
    require_ok_iff,rawLoadU8,SvmStep.ok.injEq] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,u,check,rest⟩ := op
  obtain ⟨ok,rfl⟩ := FirmPermitHeader.marker check
  grind

structure Slots (s : SvmState) (x m y z pid : Ptr) (rt : StartRule.Runtime)
    (a b d sys : Row) : Prop where
  payer : Slot s x a.raw a.funds
  margin : Slot s m b.raw b.funds
  dest : Slot s y d.raw d.funds
  system : Slot s z sys.raw sys.funds
  id : Address.Stored s pid rt.env.program
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  size : b.raw.data.length < 2^64
  fit : d.raw.data.length < 2^64

variable (q : Slots s x m y z pid rt a b d sys)
include q

theorem linked : CreateFresh.Linked s x y z a.raw d.raw sys.raw d.funds :=
  ⟨q.payer.info,q.dest.info,q.system.info,q.payer.signer,q.payer.writable,q.dest.writable,
    q.system.executable,q.dest.executable,q.dest.balance,q.fit⟩

theorem checked : OrderStart.headers x m y z pid s = .ok () t ↔
    header rt a b ∧ t = s := by
  have im : MakerHeader.Image s m b.raw :=
    ⟨q.margin.info,Nat.le_trans q.low q.margin.high,q.margin.data,q.size⟩
  have h := FirmPermitHeader.header (size := 1698) (disc := 0x30a1c450c38e1198)
    im q.id (by decide)
  have count (size : b.raw.data.length = 1698) :
      s.readU32 (dataPtr m+150) ≤ 16 ↔ Wire.read b.raw.data 150 4 ≤ 16 := by
    rw [UInt32.le_iff_toNat_le,← read32 q.margin.data 150 (by omega)]
    rfl
  simp only [OrderStart.headers,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,loadU32_ok_iff,requireNonDup_ok_iff,Owner.check,require_ok_iff,
    rawLoadU8,SvmStep.ok.injEq,decide_eq_true_eq,header]
  constructor
  · rintro ⟨_,⟨sign,rfl⟩,_,⟨w,rfl⟩,v,check,rest⟩
    obtain ⟨⟨own,sz,tag⟩,rfl⟩ := (h _).mp check
    obtain ⟨_,_,⟨rfl,rfl⟩,_,⟨le,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,rfl⟩ := rest
    exact ⟨⟨q.payer.signer.mp sign,q.payer.writable.mp w,own,sz,tag,(count sz).mp le⟩,rfl⟩
  · rintro ⟨⟨sign,w,own,sz,tag,le⟩,rfl⟩
    exact ⟨_,⟨q.payer.signer.mpr sign,rfl⟩,_,⟨q.payer.writable.mpr w,rfl⟩,
      _,(h _).mpr ⟨⟨own,sz,tag⟩,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨(count sz).mpr le,rfl⟩,
      _,⟨q.dest.info.marker,rfl⟩,_,_,⟨rfl,rfl⟩,q.system.info.marker,rfl⟩

end Program.StartHeader
