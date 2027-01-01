import AdlPermitInspect
import AdlPermitPrefix

namespace Program.AdlPermitPageData
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open Venue.Tick (Location Member)
open TickLocationImage (locationBytes)
open TickAddress (buffer args)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
variable {s t u v : SvmState} {pid r m a buf : Ptr} {rec raw : Raw} {loc : Location}
    {x : Member} {rt : Runtime} {k : Key} {bump : UInt8} {n : Nat}

structure Page (s : SvmState) (pid a : Ptr) (rt : Runtime) (raw : Raw) : Prop where
  data : MakerHeader.Image s a raw
  id : Address.Stored s pid rt.env.program
  flag : s.stackSp.toNat ≤ (a+ABI.accIsExecutableOffset).toNat
  executable : s.readU8 (a+ABI.accIsExecutableOffset) ≠ 0 ↔ raw.executable = true

theorem Page.later (h : Page s pid a rt raw) (fr : Frame s t n) : Page t pid a rt raw := by
  have := h.flag
  have := fr.level
  exact ⟨MakerHeader.later h.data fr,keyAfter h.id fr,by omega,
    by rw [SvmState.readU8,fr.keep _ h.flag];exact h.executable⟩

structure Witness (s : SvmState) (r m : Ptr) (rec : Raw) (loc : Location)
    (x : Member) : Prop where
  recordData : BytesAt s r rec.data
  recordAbove : s.stackSp.toNat ≤ r.toNat
  recSize : 124 ≤ rec.data.length
  location : BytesAt s m (locationBytes loc)
  fields : TickMemberActive.Fields s m x
  limits : TickDelta.Limits x
  above : s.stackSp.toNat ≤ m.toNat
  endPos : m.toNat+83 ≤ 2^64
  generation : s.readU64 (m+19) = word rec 100
  off : loc.offset < 64

theorem Witness.later (h : Witness s r m rec loc x) (fr : Frame s t n) :
    Witness t r m rec loc x := by
  have level := fr.level
  have low := h.above
  have cap := h.endPos
  have same (i : Nat) (fit : i ≤ 59) :
      WideMemory.value t (m+UInt64.ofNat i) = WideMemory.value s (m+UInt64.ofNat i) := by
    have pos : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j _ _ => fr.keep j (by omega))
  have m19 : (m+19).toNat = m.toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  exact ⟨OwnerScratch.keepInput h.recordData h.recordAbove (below fr),
    by have := h.recordAbove;omega,h.recSize,OwnerScratch.keepInput h.location low (below fr),
    ⟨(same 27 (by decide)).trans h.fields.qty,(same 43 (by decide)).trans h.fields.weight,
      (same 59 (by decide)).trans h.fields.cash⟩,h.limits,by omega,cap,
    (MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega))).trans h.generation,
    h.off⟩

theorem fieldEq {i j n : Nat} (x : i+n ≤ raw.data.length) (y : j+n ≤ rec.data.length) :
    Wire.read raw.data i n = Wire.read rec.data j n ↔ field raw i n = field rec j n := by
  have f := (Output.recover (field raw i n)).2
  have g := (Output.recover (field rec j n)).2
  rw [show (field raw i n).length = n by simp [field];omega] at f
  rw [show (field rec j n).length = n by simp [field];omega] at g
  exact ⟨fun h => f.symm.trans ((congrArg (encode n) h).trans g),congrArg decode⟩

theorem wordBytes {i : Nat} (wide : i+8 ≤ raw.data.length) :
    encode 8 (word raw i).toNat = field raw i 8 := by
  obtain ⟨lim,back⟩ := Output.recover (field raw i 8)
  rw [show (field raw i 8).length = 8 by simp [field];omega] at lim back
  rw [word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (show Wire.read raw.data i 8 < 2^64 from lim)]
  exact back

theorem pageWord {i : Nat} (z : Int) (wide : i+8 ≤ raw.data.length) :
    word raw i = UInt64.ofNat (z%2^64).toNat ↔ field raw i 8 = Cross.enc 8 z := by
  rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  constructor
  · intro h
    rw [←wordBytes wide,h];rfl
  · intro h
    rw [word,UInt64.toNat_ofNat']
    change decode (field raw i 8) % 2^64 = _
    rw [h,Cross.enc,show (256:Int)^8 = 2^64 by decide]
    have fit : (z%2^64).toNat < 256^8 := by omega
    rw [roundTrip _ _ fit,Nat.mod_eq_of_lt (by omega)]

end Program.AdlPermitPageData
