import ObserveFundWrite
import CreateIsoWrite

namespace Program.ObserveFundFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTerms ObserveFundBank ObserveFundHost CreateBank OwnerClock

/-! From the second allocation forward only the risk and funding
records can change. The initialized accumulator is beyond both. -/

theorem above {s t : SvmState} {p q z : Ptr} {xs ys zs : Bytes}
    (h : OwnerDual.Both s t p q xs ys) (data : BytesAt s z zs)
    (left : p.toNat+xs.length ≤ z.toNat) (right : q.toNat+ys.length ≤ z.toNat) :
    BytesAt t z zs := by
  refine ⟨data.fits,?_⟩
  intro i hi
  have bound := data.fits
  have off : (z+UInt64.ofNat i).toNat = z.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [h.frame _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),data.data]

theorem coins {s t : SvmState} {p q z : Ptr} {xs ys : Bytes}
    (h : OwnerDual.Both s t p q xs ys)
    (left : p.toNat+xs.length ≤ (z+ABI.accLamportsOffset).toNat)
    (right : q.toNat+ys.length ≤ (z+ABI.accLamportsOffset).toNat)
    (room : (z+ABI.accLamportsOffset).toNat+8 ≤ 2^64) :
    funds t z = funds s z := by
  let r := z+ABI.accLamportsOffset
  have im : BytesAt s r (encode 8 (s.readU64 r).toNat) := ⟨by rw [width];exact room,Output.word64 rfl⟩
  have out := above h im left right
  exact congrArg UInt64.toNat ((AccountImage.tagEq out (by simp [width]) (s.readU64 r)).mpr
    (List.take_of_length_le (by simp [width])))

structure Readback (u : SvmState) (x : Slots) (n : UInt64) (e : Env) (st : Raw) (ix : Bytes) : Prop where
  state : BytesAt u (AccountView.dataPtr x.st) st.data
  sAbove : u.stackSp.toNat ≤ (AccountView.dataPtr x.st).toNat
  ss : st.data.length = 51
  form : Form ix n
  bytes : BytesAt u x.msg ix
  msgAbove : u.stackSp.toNat ≤ x.msg.toNat
  gAbove : u.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  payer : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.a).toNat
  left : (AccountView.dataPtr x.a).toNat+243 ≤ (x.f+ABI.accLamportsOffset).toNat
  first : (x.f+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.f).toNat
  right : (AccountView.dataPtr x.f).toNat+283 ≤ (x.acc+ABI.accLamportsOffset).toNat
  second : (x.acc+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.acc).toNat
  tail : (AccountView.dataPtr x.acc).toNat+150 ≤ x.msg.toNat
  clock : ∀ v, GovernInput.Frame u v 112 → ObserveRisk.Clock v e

structure Saved (u post : SvmState) (x : Slots) (snapshot terms acc : Bytes) : Prop where
  payer : funds post x.g = funds u x.g
  first : funds post x.f = funds u x.f
  second : funds post x.acc = funds u x.acc
  state : BytesAt post (AccountView.dataPtr x.acc) acc
  writes : ∃ t, GovernInput.Frame u t 152 ∧
    OwnerDual.Both t post (AccountView.dataPtr x.a) (AccountView.dataPtr x.f) snapshot terms

abbrev issue (x : Slots) (n : Ptr) := Observe.initializeTerms (AccountView.dataPtr x.st)
  (AccountView.dataPtr x.a) (AccountView.dataPtr x.f) x.msg n

variable {u v : SvmState} {x : Slots} {n : UInt64} {e : Env} {st a : Raw} {ix : Bytes}

theorem inputs (h : Readback u x n e st ix) (frame : GovernInput.Frame u v 112)
    (im : GovernInput.Image u x.a a) (sz : a.data.length = 243) :
    Inputs v (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) x.msg n e st a ix := by
  have lev := frame.level
  have msg := h.msgAbove
  have out := GovernInput.after im frame
  exact ⟨h.form,h.clock v frame,OwnerScratch.keepInput h.bytes msg (GovernInput.below frame),
    OwnerScratch.keepInput h.state h.sAbove (GovernInput.below frame),out.bytes,h.ss,sz,out.above,by omega⟩

theorem complete {m : Raw} {b k : UInt8}
    (h : Readback u x n e st ix) (frame : GovernInput.Frame u v 112)
    (im : GovernInput.Image u x.a a) (sz : a.data.length = 243)
    (f : BytesAt u (AccountView.dataPtr x.f) (ObserveFundRecord.record m b false))
    (acc : BytesAt u (AccountView.dataPtr x.acc) (ObserveFundRecord.record m k true)) :
    (∀ post, issue x n v = .ok () post → eligible e st a ix n) ∧
    (eligible e st a ix n → ∃ post, issue x n v = .ok () post ∧
      Saved u post x (change a e ix).data (data m b ix n) (ObserveFundRecord.record m k true)) := by
  have i := inputs h frame im sz
  have rule := decision i
  unfold issue
  rw [ObserveFundWrite.parts]
  constructor
  · intro post ok
    obtain ⟨d,t,guard,_⟩ := (bind_ok_iff ..).mp ok
    exact ((rule d t).mp guard).1
  intro good
  have clk := (ObserveRisk.time i.clock).2
  have all := GovernInput.compose frame clk
  have base := GovernInput.below all
  have g := h.gAbove
  have payer := h.payer
  have left := h.left
  have first := h.first
  have right := h.right
  have second := h.second
  have tail := h.tail
  have limit := x.msg.toNat_lt
  have small := good.2.2.2.2.2.2
  have cap := good.2.2.2.1.2.2.2.2.2.2.1
  obtain ⟨post,save,write,len,size⟩ := ObserveFundWrite.written (e := e) h.form cap
    (OwnerScratch.keepInput h.bytes h.msgAbove base) (OwnerScratch.keepInput f (by omega) base)
    (OwnerScratch.keepInput im.bytes im.above base) sz (by omega) (by omega) small
  have kept := above write (OwnerScratch.keepInput acc (by omega) base) (by omega) (by omega)
  have debit := (CreateIsoWrite.kept (q := x.g) write (by omega) (.inr payer)).trans
    (CreateGrantClock.balance base g (by omega))
  have rent1 := (CreateIsoWrite.kept write first (.inl (by omega))).trans
    (CreateGrantClock.balance base (by omega) (by omega))
  have rent2 := (coins (z := x.acc) write (by omega) (by omega) (by omega)).trans
    (CreateGrantClock.balance base (by omega) (by omega))
  exact ⟨post,(bind_ok_iff ..).mpr ⟨_,_,(rule _ _).mpr ⟨good,rfl,rfl⟩,save⟩,
    debit,rent1,rent2,kept,stamp v,all,write⟩

end Program.ObserveFundFinish
