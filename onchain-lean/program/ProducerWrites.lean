import ProducerRegistrationWrite
import FundChunk

namespace Program.ProducerWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Apart)
open StoreImage (Updated)
open Governance (asBytes)
open ProducerRegistration
open MakerInitRule (part)
variable {s t u post : SvmState} {d o m r p z msg : Ptr} {ix : Bytes}
    {dom owner cap reg producer code : Raw} {mb rb : UInt8}

abbrev data := AccountView.dataPtr
abbrev key := AccountView.keyPtr

/-- The second writer takes its two authority keys from the completed margin. -/
theorem authority (im : BytesAt s (data m) (marginData dom owner ix mb)) :
    BytesAt s (data m+10) (asBytes dom.account.key ++ asBytes owner.account.key) := by
  let pre := MakerExitRequest.marginTag ++ [7,mb]
  let names := asBytes dom.account.key ++ asBytes owner.account.key
  let tail := part ix 8 4 ++ [0,1] ++ List.replicate 21 0 ++ encode 8 1 ++ List.replicate 1589 0
  have split : marginData dom owner ix mb = pre ++ (names ++ tail) := by
    simp only [pre,names,tail,marginData,List.append_assoc]
  rw [split] at im
  have slice := FundChunk.part im 10 64 (by
    rw [List.length_append,show pre.length = 10 by rfl,List.length_append,
      show names.length = 64 by simp [names,asBytes,width]]
    omega)
  rw [List.drop_left' (show pre.length = 10 by rfl),
    List.take_left' (show names.length = 64 by simp [names,asBytes,width])] at slice
  exact slice

structure Inputs (s : SvmState) (d o m r p z msg : Ptr) (dom owner cap producer code : Raw)
    (ix : Bytes) : Prop where
  wide : 44 ≤ ix.length
  margin : BytesAt s (data m) (Creation.zeros 1698)
  registration : BytesAt s (data r) (Creation.zeros 215)
  domain : BytesAt s (key d) (asBytes dom.account.key)
  payer : BytesAt s (key o) (asBytes owner.account.key)
  lane : BytesAt s (key m) (asBytes cap.account.key)
  program : BytesAt s (key p) (asBytes producer.account.key)
  programData : BytesAt s (key z) (asBytes code.account.key)
  signed : BytesAt s msg ix
  separate : Apart (data m) (data r) 1698 215
  md : Apart (data m) (key d) 1698 32
  mo : Apart (data m) (key o) 1698 32
  mm : Apart (data m) (key m) 1698 32
  mp : Apart (data m) (key p) 1698 32
  mz : Apart (data m) (key z) 1698 32
  mi : Apart (data m) msg 1698 ix.length
  rm : Apart (data r) (key m) 215 32
  rp : Apart (data r) (key p) 215 32
  rz : Apart (data r) (key z) 215 32
  ri : Apart (data r) msg 215 ix.length

theorem sub {q v : Ptr} {n i k : Nat} {xs : Bytes}
    (sep : Apart q v n xs.length) (im : BytesAt s v xs) (fit : i+k ≤ xs.length) (nz : 0 < k) :
    Apart q (v+UInt64.ofNat i) n k := by
  have bound := im.fits
  unfold Apart at *
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  omega

def save (d o m r p z msg : Ptr) (mb rb : UInt8) : SolanaM Unit := do
  ProducerEnroll.writeMargin m d o msg mb
  Create.init r 0x420dd5c7976ac4e7 rb
  ProducerEnroll.writeRegistration r m p z msg

structure Written (s post : SvmState) (m r : Ptr) (x y : Bytes) : Prop where
  margin : BytesAt post (data m) x
  registration : BytesAt post (data r) y
  quiet : traceOf post = traceOf s
  frame : ∀ j, ¬ inSpanNat (data m) 1698 j → ¬ inSpanNat (data r) 215 j → post.mem j = s.mem j

theorem written (h : Inputs s d o m r p z msg dom owner cap producer code ix) (a b : UInt8) :
    ∃ post, save d o m r p z msg a b s = .ok () post ∧
      Written s post m r (marginData dom owner ix a) (registrationData dom owner cap producer code ix b) := by
  have wide := h.wide
  have size := ProducerRegistrationEffect.lengths wide owner dom cap producer code a b
  have lid : 8+4 ≤ ix.length := by omega
  have digest : 12+32 ≤ ix.length := wide
  obtain ⟨t,write,first⟩ := ProducerMarginWrite.written (ix := ix) h.margin h.domain h.payer
    (FundChunk.part h.signed 8 4 lid) lid h.md h.mo (sub h.mi h.signed lid (by decide)) a
  have blank := CreateStore.preserved first h.registration (by
    rw [size.1,show (Creation.zeros 215).length = 215 from List.length_replicate]
    exact h.separate)
  have names := authority first.data
  have message := CreateStore.preserved first h.signed (by rw [size.1];exact h.mi)
  have lane := CreateStore.preserved first h.lane (by rw [size.1,asBytes,width];exact h.mm)
  have prog := CreateStore.preserved first h.program (by rw [size.1,asBytes,width];exact h.mp)
  have addr := CreateStore.preserved first h.programData (by rw [size.1,asBytes,width];exact h.mz)
  have apart : Apart (data r) (data m) 215 1698 := Or.symm h.separate
  have pair := sub (xs := marginData dom owner ix a) (by rw [size.1];exact apart)
    first.data (i := 10) (k := 64) (by rw [size.1];decide) (by decide)
  have init := (CreateStore.init blank (by rw [Creation.zeros,List.length_replicate];decide)
    ProducerRegistrationWrite.tag b).1
  obtain ⟨u,copy,second⟩ := ProducerRegistrationWrite.written (ix := ix)
    blank (FundChunk.part message 8 4 lid) (sub h.ri message lid (by decide))
    names pair lane h.rm prog h.rp addr h.rz (FundChunk.part message 12 32 digest)
    (sub h.ri message digest (by decide)) wide b
  refine ⟨u,?_,CreateStore.preserved second first.data (by rw [size.1,size.2];exact apart),
    second.data,second.quiet.trans first.quiet,?_⟩
  · unfold save
    rw [MakerClock.bind write,MakerClock.bind init]
    exact copy
  · intro j left right
    exact (second.frame j (by rw [size.2];exact right)).trans (first.frame j (by rw [size.1];exact left))

end Program.ProducerWrites
