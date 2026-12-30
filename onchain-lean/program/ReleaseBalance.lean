import ReleaseRoute

namespace Program.ReleaseBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire Portfolio OwnerImage
open ReleaseSettle ReleaseRoute ReleasePayment

/-! Read both accounts at the points where the program uses them.
Preparation and the later writes are explicit source operations. -/
structure Inputs (s u : SvmState) (b : Slots) (ctx : Ptr) (p m : Raw) (x : Row) : Prop where
  readPos : BytesAt u (AccountView.dataPtr b.pos) p.data
  posSize : p.data.length = 157
  marginSize : m.data.length = 1698
  prepared : ∃ t, Collect.prepare ctx (AccountView.dataPtr b.pos+53) (ctx+160) s = .ok () t ∧
    Tick.before ctx (AccountView.dataPtr b.record) (AccountView.dataPtr b.pos)
      (AccountView.dataPtr b.layout) t = .ok () u
  totals : CollectAdmission.Totals u ctx [x]
  parent : ∀ left z, Tick.after ctx (AccountView.dataPtr b.record) (AccountView.dataPtr b.pos)
    (AccountView.dataPtr b.layout) left u = .ok () z →
    BytesAt z (AccountView.dataPtr b.margin) m.data

variable {s t u z post : SvmState} {b : Slots} {ctx left right n : Ptr}
    {p m : Raw} {x : Row} {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes}

def after (b : Slots) (ctx left : Ptr) :=
  Tick.after ctx (AccountView.dataPtr b.record) (AccountView.dataPtr b.pos)
    (AccountView.dataPtr b.layout) left

def payment (p m : Raw) (n : Ptr) (x : Row) :=
  Venue.Release.payment (word p 45) (word m 83) (word p 137) n x

theorem prepared (h : Inputs t u b ctx p m x) :
    Prepared t u ctx (AccountView.dataPtr b.pos) (AccountView.dataPtr b.record)
      (AccountView.dataPtr b.layout) (word p 45) (word p 137) x :=
  ⟨h.prepared,h.totals,OwnerRead.wordAt h.readPos 45 (by rw [h.posSize];decide),
    OwnerRead.wordAt h.readPos 137 (by rw [h.posSize];decide)⟩

theorem agrees (h : Inputs t u b ctx p m x) :
    pay b ctx n t = .ok (left,right) z ↔
      payment p m n x = some ⟨left,right,credit x⟩ ∧ after b ctx left u = .ok () z := by
  rw [pay,ReleaseSettle.transfer (prepared h)]
  by_cases step : after b ctx left u = .ok () z
  · have read : z.readU64 (AccountView.dataPtr b.margin+83) = word m 83 :=
      OwnerRead.wordAt (h.parent left z step) 83 (by rw [h.marginSize];decide)
    rw [read]; rfl
  · simp only [after] at step ⊢
    simp only [step,and_false]

structure Linked (s t u : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (ix : Bytes) (b : Slots) (ctx : Ptr) (p m : Raw) (x : Row) : Prop where
  serialized : ValidSerializedInput s i xs 16
  count : 7 ≤ xs.length ∧ xs.length ≤ 71
  atSlots : slots i xs = b
  req : request ix
  bytes : BytesAt s (OwnerPair.message i xs) ix
  startOk : start b (UInt64.ofNat xs.length) s = .ok ctx t
  inputs : Inputs t u b ctx p m x

variable (h : Linked s t u i xs ix b ctx p m x)

include h in
theorem entry :
    Release.entry i s = .ok () post ↔ ∃ left right z,
      payment p m (CashDecoded.amount ix) x = some ⟨left,right,credit x⟩ ∧
      after b ctx left u = .ok () z ∧
      tail b ctx (CashDecoded.amount ix) left right z = .ok () post := by
  rw [ReleaseRoute.route h.serialized h.count h.req h.bytes,h.atSlots,execute,
    CollectSequence.bind h.startOk,bind_ok_iff]
  constructor
  · rintro ⟨⟨l,r⟩,v,paid,last⟩
    obtain ⟨ok,next⟩ := (agrees h.inputs).mp paid
    exact ⟨l,r,v,ok,next,last⟩
  · rintro ⟨l,r,v,ok,next,last⟩
    exact ⟨(l,r),v,(agrees h.inputs).mpr ⟨ok,next⟩,last⟩

include h in
theorem insufficient (no : Portfolio.plan (word p 45).toNat (word p 137).toNat
    (CashDecoded.amount ix).toNat [x] = none) :
    Release.entry i s = .err 6012 u := by
  rw [ReleaseRoute.route h.serialized h.count h.req h.bytes,h.atSlots,execute,
    CollectSequence.bind h.startOk,ReleaseRoute.paid,
    CollectSequence.refused (ReleaseSettle.insufficient (prepared h.inputs) no)]

include h in
theorem capped (old : Release.settle ctx (AccountView.dataPtr b.pos)
    (AccountView.dataPtr b.record) (AccountView.dataPtr b.layout) (CashDecoded.amount ix) t =
      .ok left z)
    (full : ¬ word m 83 ≤ 1000000000000000-CashDecoded.amount ix) :
    Release.entry i s = .err 6009 z := by
  obtain ⟨_,_,next,rfl⟩ := (settled (prepared h.inputs)).mp old
  have read : z.readU64 (AccountView.dataPtr b.margin+83) = word m 83 :=
    OwnerRead.wordAt (h.inputs.parent _ z next) 83 (by rw [h.inputs.marginSize];decide)
  rw [ReleaseRoute.route h.serialized h.count h.req h.bytes,h.atSlots,execute,
    CollectSequence.bind h.startOk,pay,CollectSequence.refused
      (ReleaseSettle.capped old (by rw [read];exact full))]

include h in
theorem funded (ok : Release.entry i s = .ok () post) :
    let n := CashDecoded.amount ix
    ∃ left right z, tail b ctx n left right z = .ok () post ∧
      0 < n.toNat ∧ (word p 137).toNat ≤ left.toNat ∧ right.toNat = (word m 83).toNat+n.toNat ∧
      (left.toNat : Int)+right.toNat+(credit x).atoms =
        ((word p 45).toNat : Int)+(word m 83).toNat ∧
      (credit x).atoms*unit = (credit x).pool+(credit x).dust ∧
      0 ≤ (credit x).dust ∧ (credit x).dust < unit ∧
      n.toNat ≤ capacity (word p 45).toNat (word p 137).toNat [x] := by
  obtain ⟨l,r,v,pay,_,last⟩ := (entry h).mp ok
  exact ⟨l,r,v,last,Venue.Release.releaseFunded pay⟩

end Program.ReleaseBalance
