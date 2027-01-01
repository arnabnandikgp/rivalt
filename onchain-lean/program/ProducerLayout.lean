import ProducerLevel

namespace Program.ProducerLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)

open MakerDynamic (data name)
open CreateMarginStore (Apart)

theorem left (tab : Table s p xs len) (before : i < j)
    (bound : j < xs.length) (small : n ≤ 10240) :
    Apart (data (accPtr p xs i)) (name (accPtr p xs j)) n 32 := by
  have sep := BankSetupSpace.boundary tab before bound small
  have key := (BankTable.bound tab bound).key
  unfold GovernRoute.data at sep
  exact Or.inl (by unfold data name;omega)

theorem keep {q : Ptr} {bs : Bytes} (fr : Frame u v used) (im : BytesAt u q bs)
    (hi : u.stackSp.toNat ≤ q.toNat) : BytesAt v q bs :=
  BankFundMeta.keep im (fun j lo _ => fr.keep j (Nat.le_trans hi lo))

include h many

theorem lane (fr : Scope s v p xs) :
    BytesAt v (name (margin p xs)) (Governance.asBytes (row s p xs 4).account.key) := by
  have tab := h.initial.tab
  have fourth : 4 < xs.length := by omega
  have a := (BankTable.slot tab fourth).info.address
  have head := BankCreationCarry.slot tab fourth
  have after := BankCreationCarry.slot tab (i := 5) (by omega)
  have key := (BankTable.bound tab fourth).key
  have paid := BankSetupSpace.before tab (by decide : 1 ≤ 3) (by omega)
  have sep := BankSetupSpace.boundary tab (by decide : 3 < 4) fourth (by decide : 0 ≤ 10240)
  have later := BankRegion.order tab (by decide : 4 ≤ 5) (by omega)
  have own := head.owner
  have next := after.owner
  unfold GovernRoute.data at paid sep
  apply BankFundMeta.keep a.bytes
  rw [width]
  intro j lo hi
  apply fr.keep j (Nat.le_trans a.above lo)
  unfold Away Outside payer margin reg inSpanNat
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩

include a b front

theorem blank (fr : Frame u v 208) :
    BytesAt v (data (margin p xs)) (Creation.zeros 1698) ∧
    BytesAt v (data (reg p xs)) (Creation.zeros 215) := by
  have tab := h.initial.tab
  have ctx := ProducerServices.rent h many front
  have ma := (ProducerRent.charge ctx a).2.zero
  have rb := (ProducerRent.chargeBoth ctx a b).2.zero
  have low := tab.below
  have act := (h.first t mb a).1.stack
  have call := (h.second t u mb _ a b).1
  have next := call.stack
  have pos := BankCreationCarry.slot tab (i := 4) (by omega)
  have dest := BankCreationCarry.slot tab (i := 5) (by omega)
  have f := pos.low
  have g := dest.low
  have off := pos.data
  have here := dest.data
  have own := dest.owner
  have sep := BankSetupSpace.boundary tab (by decide : 4 < 5) (by omega) (by decide : 1698 ≤ 10240)
  unfold GovernRoute.data at sep
  have m : BytesAt u (data (margin p xs)) (Creation.zeros 1698) :=
    BankSetupMap.read call ma (by unfold data margin;omega)
      (BankSetupSpace.before tab (by decide : 1 ≤ 4) (by omega))
      (by rw [Creation.zeros,List.length_replicate];change
            (AccountView.dataPtr (accPtr p xs 4)).toNat + 1698 ≤
              (AccountView.ownerPtr (accPtr p xs 5)).toNat;omega)
  exact ⟨keep fr m (by unfold data margin;omega),keep fr rb (by unfold data reg;omega)⟩

theorem inputs (fr : Frame u v 208) (wide : 44 ≤ len.toNat) :
    ProducerWrites.Inputs v (dom p xs) (payer p xs) (margin p xs) (reg p xs)
      (producer p xs) (code p xs) (ix p xs) (row s p xs 3) (row s p xs 1)
      (row s p xs 4) (row s p xs 6) (row s p xs 7) (message s p xs len) := by
  have tab := h.initial.tab
  have here := later (ProducerLate.scope h a b) fr
  have owner := (ProducerRent.chargeBoth (ProducerServices.rent h many front) a b).2.signer
  have header (i : Nat) (hi : i < xs.length) (ad : i ≠ 1) (am : i ≠ 4) (ar : i ≠ 5) :=
    (retained tab many hi ad am ar here).1.info.address.bytes
  obtain ⟨m,r⟩ := blank h many front a b fr
  exact ⟨by rw [message,BankWire.length];exact wide,m,r,
    header 3 (by omega) (by decide) (by decide) (by decide),(keyAfter owner fr).bytes,
    lane h many here,header 6 (by omega) (by decide) (by decide) (by decide),
    header 7 (by omega) (by decide) (by decide) (by decide),ProducerScope.instruction tab many here,
    .inl (BankSetupSpace.separate tab (by decide : 4 < 5) (by omega) (by decide)),
    .inr (BankSetupSpace.key tab (by decide : 3 ≤ 4) (by omega)),
    .inr (BankSetupSpace.key tab (by decide : 1 ≤ 4) (by omega)),
    .inr (BankSetupSpace.key tab (by decide : 4 ≤ 4) (by omega)),
    left tab (by decide : 4 < 6) (by omega) (by decide),
    left tab (by decide : 4 < 7) (by omega) (by decide),
    .inl (BankSetupSpace.message tab (i := 4) (by omega) (by decide)),
    .inr (BankSetupSpace.key tab (by decide : 4 ≤ 5) (by omega)),
    left tab (by decide : 5 < 6) (by omega) (by decide),
    left tab (by decide : 5 < 7) (by omega) (by decide),
    .inl (BankSetupSpace.message tab (i := 5) (by omega) (by decide))⟩

abbrev marginImage (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (k : UInt8) :=
  ProducerRegistration.marginData (row s p xs 3) (row s p xs 1) (message s p xs len) k

abbrev registrationImage (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (k : UInt8) :=
  ProducerRegistration.registrationData (row s p xs 3) (row s p xs 1) (row s p xs 4)
    (row s p xs 6) (row s p xs 7) (message s p xs len) k

theorem finishable (ok : late p len xs u = .ok () v) :
    ∃ post, finish p xs mb rb v = .ok () post ∧
      ProducerWrites.Written v post (margin p xs) (reg p xs)
        (marginImage s p xs len mb) (registrationImage s p xs len rb) := by
  have proof := ProducerLate.spec h many front a b
  have fr := proof.frame v ok
  have wide := (proof.iff.mp ⟨v,ok⟩).2.1
  exact ProducerWrites.written (inputs h many front a b fr wide) mb rb

end Program.ProducerLayout
