import FlatDefaultMove

namespace Program.FlatDefaultTests
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultMove (Paid)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (difference)
open WideValue (join)
open WideMemory (value)
open SweepFeesEligible (requireStep)
open FlatDefaultLimits (sequence)

theorem lim {xs : Bytes} {x y : Ptr} (im : BytesAt s p xs) (i : Nat)
    (wide : i+16 ≤ xs.length) :
    FlatDefault.fits (p+UInt64.ofNat i) x y s = .ok () t ↔
      Wire.read xs i 16 + join x y < 2^128 ∧ t = s := by
  rw [FlatDefault.fits,load,load,UInt64.add_zero,require_ok_iff,FlatDefaultLimits.fits,
    ← WideMemory.read im i wide]
  rfl

theorem proceed {op next : SolanaM Unit} {P : Prop}
    (h : ∀ {t}, op s = .ok () t ↔ P ∧ t = s) :
    (do op;next : SolanaM Unit) s = .ok () t ↔ P ∧ next s = .ok () t := by
  rw [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,a,c⟩
    obtain ⟨d,rfl⟩ := h.mp a
    exact ⟨d,c⟩
  · exact fun a => ⟨s,h.mpr ⟨a.1,rfl⟩,a.2⟩

theorem zeroHigh (x : Ptr) : join x 0 = x.toNat := by
  rw [join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero]

theorem atomValue (h : accounting b) :
    join (atom b) 0 = draw b ∧ join (returned b) 0 = refund b :=
  ⟨(zeroHigh _).trans (nfit h.2.2.2.1),(zeroHigh _).trans (rfit h)⟩

theorem roomChecked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (acc : accounting b) (valid : valid b) :
    FlatDefault.room (dataPtr q.i) (dataPtr q.j) (atom b) (returned b) (low b) (high b) t =
      .ok () u ↔ room b ∧ u = t := by
  have enc := FlatDefaultDebt.exactDebt (FlatDefaultDebt.encodedDebt im.ip.bytes w.ip) valid acc.1
  have i : BytesAt t (dataPtr q.i) b.i.raw.data := (h.frame.original sp 8 im.i).image
  have j : BytesAt t (dataPtr q.j) b.j.raw.data := (h.frame.original sp 16 im.j).image
  have sz := w.j
  have a : t.readU64 (dataPtr q.i+84) = word b.i.raw 84 := OwnerRead.wordAt i 84 w.i
  have c : t.readU64 (dataPtr q.j+196) = word b.j.raw 196 := OwnerRead.wordAt j 196 w.j
  rw [FlatDefault.room,load,load,a,c,requireStep,Bool.and_eq_true,sequence,sequence,wordNat,wordNat,
    show (148:Ptr) = UInt64.ofNat 148 by rfl,show (164:Ptr) = UInt64.ofNat 164 by rfl,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,proceed (lim j 148 (by omega)),proceed (lim j 164 (by omega)),lim j 180 (by omega),
    (atomValue acc).1,(atomValue acc).2,enc]
  simp only [room,advances,and_assoc]

theorem total (h : accounting b) :
    decide (UInt64.ofNat (allocated b) + difference b ≤ Cash.cap) = true ↔ allocated b + net b ≤ cap := by
  have a := h.2.1.2.2.1
  have d := Nat.le_trans (residues h).2.2.2.2 (charges h.2.2.2.1).1
  have fit : (UInt64.ofNat (allocated b)).toNat = allocated b := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt a (by decide : cap < 2^64))]
  have netFit : (difference b).toNat = net b := FlatDefaultBudget.netFit h
  rw [decide_eq_true_eq,UInt64.le_iff_toNat_le,plus (by rw [fit,netFit];unfold cap at a d;omega),
    fit,netFit]
  rfl

theorem countersChecked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (acc : accounting b) :
    FlatDefault.counters (dataPtr q.ma) (dataPtr q.r) (dataPtr q.l) (dataPtr q.pool)
      (UInt64.ofNat (allocated b)) (difference b) t = .ok () u ↔ counters b ∧ u = t := by
  have r : t.readU64 (dataPtr q.r+108) = word b.r.raw 108 :=
    OwnerRead.wordAt (raw:=b.r.raw) (p:=dataPtr q.r) (h.frame.original sp 7 im.r).image
      108 (by have := w.r;omega)
  have ma : t.readU64 (dataPtr q.ma+101) = word b.ma.raw 101 :=
    OwnerRead.wordAt (raw:=b.ma.raw) (p:=dataPtr q.ma) (h.frame.original sp 4 im.ma).image
      101 (by have := w.ma;omega)
  have pool : t.readU64 (dataPtr q.pool+80) = word b.pool.raw 80 :=
    OwnerRead.wordAt (raw:=b.pool.raw) (p:=dataPtr q.pool) (h.frame.original sp 15 im.pool).image
      80 (by have := w.pool;omega)
  have l : t.readU64 (dataPtr q.l+68) = word b.l.raw 68 :=
    OwnerRead.wordAt (raw:=b.l.raw) (p:=dataPtr q.l) (h.frame.original sp 12 im.l).image
      68 (by have := w.l;omega)
  rw [FlatDefault.counters,requireStep,total acc,load,load,load,load,r,ma,pool,l,require_ok_iff]
  simp only [Bool.and_eq_true,sequence,wordNat,counters,advances,and_assoc]

abbrev tests (q : Slots) (b : Bundle) :=
  FlatDefaultOffer.tests q (atom b) (returned b) (low b) (high b) (UInt64.ofNat (allocated b))

theorem checked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (acc : accounting b) (valid : valid b) :
    tests q b t = .ok () u ↔ room b ∧ counters b ∧ u = t := by
  unfold tests FlatDefaultOffer.tests
  rw [proceed (roomChecked im w sp h acc valid)]
  exact and_congr_right fun _ => countersChecked im w sp h acc

end Program.FlatDefaultTests
