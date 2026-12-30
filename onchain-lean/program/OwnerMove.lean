import OwnerFlow

namespace Program.OwnerMove
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEntry OwnerThree OwnerTriple OwnerErrors OwnerEvents
open OwnerPair (message program)
open OwnerAdmission (acc signer)

abbrev disc : UInt64 := 0xbbe8ba5283778020
abbrev amount (data : Bytes) := UInt64.ofNat (read data 8 8)
abbrev into (data : Bytes) := read data 16 1 == 1

structure WireForm (data : Bytes) : Prop where
  tag : data.take 8 = [32,128,119,131,82,186,232,187]
  length : data.length = 17
  direction : read data 16 1 ≤ 1

theorem request {data : Bytes} (wire : WireForm data) : Request data 17 disc :=
  ⟨by decide,wire.tag,by decide,by decide⟩

theorem ne {data : Bytes} (wire : WireForm data) : data ≠ [116,223,191,72,63,82,23,90] := by
  intro h
  have := wire.length
  simp [h] at this

theorem arg {s : SvmState} {ix : Ptr} {data : Bytes} (im : OwnerImage.BytesAt s ix data)
    (fit : 16 ≤ data.length) : s.readU64 (ix+8) = amount data := by
  have h : (s.readU64 (ix+8)).toNat = read data 8 8 := OwnerImage.read64 im 8 fit
  rw [amount,← h,UInt64.ofNat_toNat]

theorem field {s : SvmState} {ix : Ptr} {data : Bytes} (im : OwnerImage.BytesAt s ix data)
    (len : data.length = 17) : (s.readU8 (ix+16)).toNat = read data 16 1 := by
  have one : (data.drop 16).take 1 = [data[16]'(by omega)] := by
    apply List.ext_getElem (by simp [len])
    intro i hi hi'
    have zero : i = 0 := by simp at hi';omega
    subst i
    rw [List.getElem_take,List.getElem_drop]
    rfl
  rw [Wire.read,one,SvmState.readU8,show s.mem (ix+16) = data[16]'(by omega) from im.data 16 (by omega)]
  simp [decode]

theorem flag {s : SvmState} {ix : Ptr} {data : Bytes} (im : OwnerImage.BytesAt s ix data)
    (wire : WireForm data) : (s.readU8 (ix+16)).toNat = read data 16 1 :=
  field im wire.length

theorem decoded {s : SvmState} {ix len : Ptr} {data : Bytes}
    (im : OwnerImage.BytesAt s ix data) (n : 17 ≤ len) (wire : WireForm data) :
    Owner.movementArgs ix len disc s = .ok () s := by
  have good : s.readU8 (ix+16) ≤ 1 :=
    UInt8.le_iff_toNat_le.mpr (by rw [flag im wire];exact wire.direction)
  simp only [Owner.movementArgs,disc,beq_self_eq_true,ite_true,SolanaM.require,
    Bind.bind,SolanaM.bind,decide_eq_true n,SolanaM.pure,loadU8,rawLoadU8,decide_eq_true good]

theorem restrict {s t : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {a c : Raw} {raw data : Bytes}
    (ready : Ready s t i xs a c raw) (args : raw.take 17 = data) : Ready s t i xs a c data := by
  subst data
  refine ⟨ready.images,⟨?_,?_⟩,ready.keep,ready.trace,ready.level⟩
  · have bound := ready.ix.fits;rw [List.length_take];omega
  intro j hj
  rw [List.getElem_take]
  exact ready.ix.data j (by rw [List.length_take] at hj;omega)

theorem route {s t : SvmState} {len : Ptr} (nbytes : 17 ≤ len) {i : Ptr} {xs : List SerializedAccSpec} {a c : Raw} {data : Bytes}
    (ready : Ready s t i xs a c data) (ms : a.data.length = 1698)
    (count : read a.data 150 4 ≤ 16) (wire : WireForm data) :
    OwnerThree.run i len disc xs t =
      if Venue.Owner.clear a then
        OwnerFlow.run (acc i xs) (other i xs) (amount data) false (into data) t
      else .err 6012 t := by
  have clear := OwnerProof.clearMarginOutcome (OwnerRead.margin ready.images.left ms count)
  have n := arg ready.ix (by rw [wire.length];decide)
  have dir := flag ready.ix wire
  have good : decide (t.readU8 (message i xs+16) ≤ 1) = true :=
    decide_eq_true (UInt8.le_iff_toNat_le.mpr (by rw [dir];exact wire.direction))
  have eq : (t.readU8 (message i xs+16) == 1) = into data := by
    apply Bool.eq_iff_iff.mpr
    rw [into,beq_iff_eq,beq_iff_eq,← UInt8.toNat_inj,dir]
    rfl
  have ok : ∀ u, Owner.check true u = .ok () u := fun _ => rfl
  simp only [OwnerThree.run,show (disc == 0xaa4ea730f1878f3b) = false by decide,
    show (disc == 0xbbe8ba5283778020) = true by decide,Bool.false_eq_true,ite_false,
    decide_eq_true nbytes,Bool.and_self,Bind.bind,SolanaM.bind,ok,OwnerRoutes.isolated,
    show Owner.clear (AccountView.dataPtr (acc i xs)) t = _ from clear]
  cases Venue.Owner.clear a
  · rfl
  simp only [ite_true,loadU64,rawLoadU64,loadU8,rawLoadU8,n,eq,good,ok]
  cases into data <;> rfl

theorem trace {data : Bytes} (wire : WireForm data) (r : Runtime) (now : RiskWire.Clock) (o a c : Raw) :
    OwnerFault.first (OwnerFault.checks r now data [o,a,c]) =
      if parentOK r o a then
        if Venue.Owner.isolated r o a c then
          if Venue.Owner.flat c then
            if Venue.Owner.clear a then
              OwnerFault.first (OwnerFlow.limits a c false (into data) (amount data))
            else some (.custom 6012)
          else some (.custom 6012)
        else some (.custom 6005)
      else some (.custom 6006) := by
  cases empty : Venue.Owner.flat c <;>
    simp [OwnerFault.checks,wire.tag,wire.length,wire.direction,ne wire,OwnerFault.move,
      OwnerFault.position,OwnerFault.first,parentOK,empty,OwnerFlow.limits,OwnerFlow.src,
      OwnerFlow.dst,OwnerFlow.offset,into,amount]

structure Layout (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (now : RiskWire.Clock) (used : Nat) : Prop where
  room : 240 + used < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  align : s.stackSp.toNat % 8 = 0
  clock : now.slot = s.slot.toNat
  firstEnd : (AccountView.keyPtr (acc i xs)).toNat + 32 ≤ (parent i xs).toNat
  middle : (parent i xs).toNat + 1698 ≤ (AccountView.keyPtr (other i xs)).toNat
  secondEnd : (AccountView.keyPtr (other i xs)).toNat + 32 ≤ (second i xs).toNat

theorem headers {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock} {used : Nat}
    (link : InputView s i xs r o a c len data) (layout : Layout s i xs now used) :
    OwnerPay.Headers s (acc i xs) (other i xs) a c (UInt64.ofNat now.slot) used :=
  ⟨layout.room,layout.below,layout.align,by rw [layout.clock,UInt64.ofNat_toNat],
    link.first.info.address,link.info.address,layout.firstEnd,layout.middle,layout.secondEnd⟩

theorem receiptFor {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock}
    {len : Ptr} {raw : Bytes}
    (link : Linked s i xs r o a c len raw) (req : Request raw len disc)
    (n : 17 ≤ len) (args : raw.take 17 = data)
    (wire : WireForm data) (layout : Layout s i xs now 224)
    (init : Initialized r o a c) :
    Matches s i xs r now o a c data (Owner.entry i s) := by
  obtain ⟨t,u,ready,silent,step⟩ := execute link req init
    (fun _ h => decoded (restrict h args).ix n wire)
  have ready := restrict ready args
  have reasonEq := trace wire r now o a c
  rw [step]
  cases mode : parentOK r o a
  · apply failure silent
    rw [reasonEq,mode]; rfl
  rw [ite_eq_left rfl]
  cases active : Venue.Owner.isolated r o a c
  · apply failure ready.trace
    rw [reasonEq,mode,active]; rfl
  rw [ite_eq_left rfl]
  cases empty : Venue.Owner.flat c
  · apply failure ready.trace
    rw [reasonEq,mode,active,empty]; rfl
  rw [ite_eq_left rfl,route n ready link.first.size init.first.count wire]
  cases clear : Venue.Owner.clear a
  · apply failure ready.trace
    rw [reasonEq,mode,active,empty,clear]; rfl
  rw [ite_eq_left rfl]
  have result := OwnerFlow.result (pair := false) (o := o) (headers link.toInputView layout)
    (by decide) ready.level ready.keep ready.trace ready.images link.first.size link.size
    init.first.owner (amount data) (into data)
  cases run : OwnerFlow.run (acc i xs) (other i xs) (amount data) false (into data) u with
  | err code v =>
    rw [run] at result
    apply failure result.2
    rw [reasonEq,mode,active,empty,clear]
    exact result.1.symm
  | ok val post =>
    cases val
    rw [run] at result
    obtain ⟨l,b,seq,g,pay,rev,_,eff⟩ := result.2
    apply success (ne wire) _ eff
    simp only [OwnerFlow.src,OwnerFlow.dst,OwnerFlow.offset,Bool.false_eq_true,ite_false,amount,into,beq_iff_eq] at pay
    simp [Venue.Owner.dispatch,wire.tag,wire.length,wire.direction,active,Venue.Owner.movePosition,
      guard,empty,clear,pay,rev,OwnerPay.event,OwnerFlow.update,OwnerFlow.revise,
      OwnerFlow.kind,amount,into]

theorem decisionsFor {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock}
    {len : Ptr} {raw : Bytes}
    (link : Linked s i xs r o a c len raw) (req : Request raw len disc)
    (n : 17 ≤ len) (args : raw.take 17 = data)
    (wire : WireForm data) (layout : Layout s i xs now 224) :
    Agrees s i xs r now o a c data := by
  apply OwnerTriple.decisions (P := Initialized r o a c)
    (fun _ ok => fromProgram link req ok) _ (receiptFor link req n args wire layout)
  intro z ok
  have spec := (OwnerContract.move_iff _ _ _ _ _ _ _ wire.tag wire.length).mp ok
  exact fromHost ((OwnerContract.child_iff ..).mpr spec.2.1)

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s i xs r o a c 17 data) (wire : WireForm data) (layout : Layout s i xs now 224)
    (init : Initialized r o a c) :
    Matches s i xs r now o a c data (Owner.entry i s) :=
  receiptFor link (request wire) (by decide) (List.take_of_length_le (by rw [wire.length]; decide)) wire layout init

theorem decisions {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s i xs r o a c 17 data) (wire : WireForm data) (layout : Layout s i xs now 224) :
    Agrees s i xs r now o a c data :=
  decisionsFor link (request wire) (by decide) (List.take_of_length_le (by rw [wire.length]; decide)) wire layout

end Program.OwnerMove
