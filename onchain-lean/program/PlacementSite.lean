import PlacementPageDecision

namespace Program.PlacementSite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open TickOldCell (saved)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open Governance (field)
variable {s t u v w z : SvmState} {p len height ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location}

open PlacementPageSlot (Slot)
open TickPriorPage (loaded)
open TickInspect (signLot)

open PlacementMemberDecision (kind Valid Built)
open TickMemberRead (orders)
open TickMemberWeight (member)
open Venue.Release (leg)
open TickLocationImage (locationBytes)
open PlacementMemberSource (Source)

def origin (ip : Raw) := member (leg ip) (word ip 45) (word ip 149)
def site (ip layout : Raw) := Venue.Tick.atTick (origin ip) (word layout 46).toNat
def shard (rec : Raw) := Wire.read rec.data 79 2

def Admitted (ip rec layout : Raw) :=
  PlacementMemberWidth.Eligible ip (word ip 45) (word ip 149) (word layout 46) ∧
    kind ip = byte rec 81 ∧ (kind ip = 2 → Wire.read rec.data 92 16 = 0)

structure Data (s : SvmState) (ctx a r l : Ptr) (ip rec layout : Raw) : Prop where
  src : Source s ctx a ip
  record : BytesAt s r rec.data
  recSize : rec.data.length = 124
  high : 0x400000000 ≤ r.toNat
  layoutData : BytesAt s l layout.data
  width : layout.data.length = 64
  limit : ctx.toNat+424 ≤ 0x400000000
  aligned : PlacementTickEntry.Aligned rec layout

variable (d : Data s ctx a r l ip rec layout)
include d

theorem terms : Valid s a r l ip ↔ Admitted ip rec layout := by
  have sz := d.src.size
  have ex := d.recSize
  have ls := d.width
  have tag : s.readU8 (r+81) = byte rec 81 := AccountImage.asByte d.record 81 (by omega)
  have zero : WideMemory.value s (r+92) = Wire.read rec.data 92 16 :=
    WideMemory.read d.record 92 (by omega)
  rw [Valid,Admitted,tag,zero,show s.readU64 (a+45) = word ip 45 from
    OwnerRead.wordAt d.src.data 45 (by omega),show s.readU64 (a+149) = word ip 149 from
    OwnerRead.wordAt d.src.data 149 (by omega),show s.readU64 (l+46) = word layout 46 from
    OwnerRead.wordAt d.layoutData 46 (by omega)]

theorem market : field rec 75 4 = field layout 42 4 := by
  have eq : decode (field rec 75 4) = decode (field layout 42 4) := d.aligned.1
  have x := (Output.recover (field rec 75 4)).2
  have y := (Output.recover (field layout 42 4)).2
  rw [show (field rec 75 4).length = 4 by simp [field,d.recSize],eq] at x
  rw [show (field layout 42 4).length = 4 by simp [field,d.width]] at y
  exact x.symm.trans y

theorem live (active : kind ip = 1) (good : Admitted ip rec layout)
    (built : Built s t ctx a l ip) :
    TickMemberFrame.Frame s t (ctx+240) 96 ∧
    TickLocate.valid (site ip layout) ∧
    BytesAt t (ctx+240) (locationBytes (site ip layout)) ∧
    signLot t (ctx+240) = (leg ip).q := by
  obtain ⟨off,nz⟩ := (TickMemberTag.indexed ..).mp active
  have sz := d.src.size
  have ls := d.width
  have cash : s.readU64 (a+45) = word ip 45 := OwnerRead.wordAt d.src.data 45 (by omega)
  have fraction : s.readU64 (a+149) = word ip 149 := OwnerRead.wordAt d.src.data 149 (by omega)
  have scale : s.readU64 (l+46) = word layout 46 := OwnerRead.wordAt d.layoutData 46 (by omega)
  obtain ⟨_,fields⟩ := built
  simp only [off,Bool.false_eq_true,ite_false,ite_eq_right nz,cash,fraction,scale] at fields
  have range : TickLocate.valid (site ip layout) := by
    rcases good.1.2.2 with pending | flat | fits
    · rw [off] at pending;contradiction
    · exact (nz flat).elim
    · exact fits
  have qty : WideMemory.value t (ctx+240+27) = WideDivide.pack (leg ip).q := fields.2.1.qty
  have bound := (LaneCashFields.priorBound d.src.valid).2
  exact ⟨fields.1,range,fields.2.2,by rw [TickInspect.signLot,qty,FundSigned.representable _ (by omega)]⟩

end Program.PlacementSite
