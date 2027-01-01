import BackstopExitInput
import BackstopExitWrite
import BackstopExitEvent

namespace Program.BackstopExitSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BankTable (member)
open GovernInput (Frame)
open FundBuffer (Source)
open Governance (asBytes)
open BackstopExitWrite (fields sameLength)

structure Layout (q : Slots) (f : Fixed) : Prop where
  before : (dataPtr q.m).toNat+f.margin.raw.data.length ≤ (dataPtr q.c).toNat
  key : (keyPtr q.c).toNat+32 ≤ (dataPtr q.c).toNat

theorem layout (h : Input s p len xs rt (f.list rest)) (diff : distinct f = true) :
    Layout (slots p len xs) f := by
  have many := BackstopExitInput.many h
  have orig := (BackstopExitInput.unique h).mpr diff
  have slot (i : Nat) (lt : i < 3) :=
    BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i lt)
  have root := slot 1 (by decide)
  have cap := slot 2 (by decide)
  have len := (BackstopExitInput.slot h orig (r:=f.margin) (i:=1) (by decide) rfl).2
  exact ⟨by rw [len];exact (BankSpan.disjoint root cap).2,(BankSpan.before cap).1⟩

structure Sources (s : SvmState) (q : Slots) (f : Fixed) : Prop where
  root : Source s (dataPtr q.m) f.margin.raw.data
  cap : Source s (dataPtr q.c) f.capacity.raw.data
  key : Source s (keyPtr q.c) (asBytes f.capacity.raw.account.key)
  layout : Layout q f
  wide : 162 ≤ f.margin.raw.data.length
  fit : 127 ≤ f.capacity.raw.data.length

theorem sources (im : Images s q rt f) (head : header rt f) (loc : Layout q f)
    (fr : Frame s t 264) : Sources t q f := by
  have c := MakerHeader.later im.capacity fr
  have m := MakerHeader.later im.margin fr
  exact ⟨⟨m.bytes,m.above⟩,⟨c.bytes,c.above⟩,⟨c.info.address.bytes,c.info.address.above⟩,
    loc,head.2.1.2.1,head.2.2.2.1.2.1⟩

theorem logged (im : Sources s q f) (room : 240 ≤ s.stackSp.toNat)
    (save : FundChunk.Chunk s u (dataPtr q.c+110) 17 (fields rt.now f.capacity.raw))
    (post : BytesAt u (dataPtr q.c) (updated rt.now f.capacity.raw)) :
    ∃ t, BackstopExit.emit (dataPtr q.m) (dataPtr q.c) (keyPtr q.c) u = .ok () t ∧
      GovernEmit.Emits u t (payload rt f) := by
  have hi := im.cap.image.fits
  have size := im.fit
  have entry : (dataPtr q.c+110).toNat = (dataPtr q.c).toNat+110 :=
    u64_add_ofNat_toNat_noWrap (k:=110) (by omega)
  have up : Source u (dataPtr q.c) (updated rt.now f.capacity.raw) :=
    ⟨post,by rw [save.level];exact im.cap.above⟩
  have margin : Source u (dataPtr q.m) f.margin.raw.data :=
    ⟨save.keep im.root.image (.inr (by have := im.layout.before;omega)),
     by rw [save.level];exact im.root.above⟩
  have widthKey : (asBytes f.capacity.raw.account.key).length = 32 := width ..
  have key : Source u (keyPtr q.c) (asBytes f.capacity.raw.account.key) :=
    ⟨save.keep im.key.image (.inr (by have := im.layout.key;omega)),
     by rw [save.level];exact im.key.above⟩
  exact BackstopExitEvent.logged margin im.wide up (by rw [sameLength im.fit];exact im.fit)
    key widthKey (by rw [save.level];exact room)

end Program.BackstopExitSpace
