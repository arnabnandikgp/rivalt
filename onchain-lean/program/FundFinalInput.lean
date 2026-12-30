import FundFinalWire

namespace Program.FundFinalInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundFinalAdmission FundFinalRoute FundFinalWire

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (p : Slots)
    (e : Env) (y : Rows) (ix : Bytes) (size : Ptr := 16) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 5
  atSlots : slots i xs size = p
  head : ix.take 8 = tag
  len : ix.length = 16
  bytes : BytesAt s (OwnerPair.message i xs) ix
  msg : s.stackSp.toNat ≤ p.msg.toNat
  cfg : FundConfig.Valid y.f
  im : Images s p e y
  address : Responses s p e y
  room : 808 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = e.clock.time
  riskSep : (AccountView.dataPtr p.a).toNat+243 ≤ (AccountView.dataPtr p.f).toNat
  fundSep : (AccountView.dataPtr p.f).toNat+283 ≤ (AccountView.dataPtr p.x).toNat

abbrev Effect (s t : SvmState) (p : Slots) (out : FundingWire.Final) :=
  FundLedger.Effect s t s.stackSp.toNat (AccountView.dataPtr p.a) (AccountView.dataPtr p.f)
    (AccountView.dataPtr p.x) out

variable {s t : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {size : Ptr} (h : Linked s i xs p e y ix size)

include h in
theorem admission : Spec s (FundFinalAdmission.admit p s) 376 (Allowed e y) :=
  checked h.im h.address (by have := h.room;omega)

include h in
theorem inputs (yes : Allowed e y) (fr : Frame s t 376) :
    FundCloseInput.Input t (AccountView.dataPtr p.m) (AccountView.dataPtr p.a)
      (AccountView.dataPtr p.f) (AccountView.dataPtr p.x) y.m y.a y.f y.x e.clock := by
  have lev := fr.level
  have := h.room
  have := h.below
  have := h.aligned
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  have z := h.im
  have a := after z.a fr
  have m := after z.m fr
  exact ⟨⟨a.bytes,(after z.f fr).bytes,(after z.x fr).bytes,z.asize,z.fs,z.xs⟩,
    m.bytes,z.ms,h.cfg,FundAccounts.count yes.2.2.2.1,m.above,a.above,h.riskSep,h.fundSep,
    by omega,by omega,by omega,by rw [trace.2.1,h.slot],by rw [trace.1,h.time]⟩

include h in
theorem executeStep (ok : FundFinalAdmission.admit p s = .ok () t) :
    FundSpec.Spec t (step p (t.readU64 (p.msg+8))) (Valid e ix y)
      (fun post => Effect s post p (output e y)) := by
  have check := admission h
  have fr := check.frame t ok
  have im := inputs h (check.iff.mp ⟨_,ok⟩) fr
  have msg : BytesAt s p.msg ix := by rw [← h.atSlots];exact h.bytes
  have afterMsg : BytesAt t p.msg ix :=
    FundEvent.move msg (fun j lo _ => fr.keep j (Nat.le_trans h.msg lo))
  have epoch : (t.readU64 (p.msg+8)).toNat = Wire.read ix 8 8 :=
    read64 afterMsg 8 (by rw [h.len];decide)
  have lev := fr.level
  have prog := FundFinish.run im (t.readU64 (p.msg+8))
  rw [epoch] at prog
  exact prog.map Iff.rfl (fun _ _ effect => effect.lift (by omega) fr.keep fr.trace)

theorem run (link : Linked s i xs p e y ix) (post : SvmState) :
    Fund.entry i s = .ok () post ↔ ∃ u, FundFinalAdmission.admit p s = .ok () u ∧
      step p (u.readU64 (p.msg+8)) u = .ok () post := by
  rw [route link.serialized link.count link.len link.head link.bytes,link.atSlots]
  exact splitRun ..

end Program.FundFinalInput
