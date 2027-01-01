import LaneStartScope

namespace Program.LaneStartAfter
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
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)

structure Search (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (addr : List Bytes → Option Key) : Prop where
  registration : ∀ v, Frame u v 72 → MakerExitLookup.regResult v (reg p xs) (program p xs len) =
    addr (MakerExitRequest.registrationSeeds (row s p xs 3))
  root : ∀ v, Frame u v 160 →
    MakerExitLookup.marginResult v (payer p xs) (reg p xs) (margin p xs) (program p xs len) =
      addr (MakerExitRequest.marginSeeds (row s p xs 1) (row s p xs 3) (row s p xs 4))
  listed : ∀ v, Frame u v 264 → GovernLookup.marketResult v (market p xs) (program p xs len) =
    addr (LaneStartWire.marketSeeds (row s p xs 5))
  cap : ∀ v, Frame u v 352 → LaneEndAddresses.budgetResult v (budget p xs) (market p xs) (program p xs len) =
    addr (LaneEndWire.budgetSeeds (row s p xs 6) (row s p xs 5))

theorem writable (tab : Table s p xs len) (size : 14 ≤ xs.length) (hi : i < xs.length)
    (np : i ≠ 1) (ip : i ≠ 7) (il : i ≠ 8) (sc : Scope s v p xs) :
    v.stackSp.toNat ≤ (accPtr p xs i+ABI.accIsWritableOffset).toNat ∧
    (v.readU8 (accPtr p xs i+ABI.accIsWritableOffset) ≠ 0 ↔ (row s p xs i).account.writable = true) := by
  have bb := BankTable.bound tab hi
  have base := Nat.le_trans tab.below bb.base
  have top := bb.limit
  have d := bb.data
  have bound := MakerInitRead.fit tab hi
  have off : (accPtr p xs i+ABI.accIsWritableOffset).toNat = (accPtr p xs i).toNat+2 :=
    u64_add_ofNat_toNat_noWrap (k:=2) (by omega)
  have st := sc.stack
  refine ⟨by omega,?_⟩
  rw [SvmState.readU8,LaneStartScope.outsideSlot tab size hi np ip il sc _ (by omega) (by omega)]
  exact (BankTable.slot tab hi).writable

include h a b
theorem scope : Scope s u p xs :=
  together (h.first t mb a).1 (h.second t u mb rb a b).1

include many front

omit b in
theorem full : Full s p xs len env addr := by
  have pay := (LaneStartRent.charge (rent h many front) a).1.1.1.1
  simp only [Creation.payer,Bool.and_eq_true,beq_iff_eq] at pay
  exact LaneStartFront.full.mpr ⟨front,pay.1.2,pay.2⟩

theorem input (lookup : Search s u p len xs addr) (f : Frame u v 72) :
    LaneStartAuthority.Context v (payer p xs) (reg p xs) (margin p xs) (market p xs)
      (budget p xs) (program p xs len) (runtime s env addr).env
      (row s p xs 1) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6) := by
  have tab := h.initial.tab
  have sc := later (scope h a b) f
  have ma := writable tab many (i:=4) (by omega) (by decide) (by decide) (by decide) sc
  have bu := writable tab many (i:=6) (by omega) (by decide) (by decide) (by decide) sc
  have paid := (LaneStartRent.chargeBoth (rent h many front) a b).2
  have room := (h.second _ _ _ _ a b).2.1
  have sp := f.level
  obtain ⟨_,_,_,_,_,r,m,k,g⟩ := front
  exact ⟨keyAfter paid.signer f,
    (retained tab many (i:=3) (by omega) (by decide) (by decide) (by decide) sc).1.toImage,
    (retained tab many (i:=4) (by omega) (by decide) (by decide) (by decide) sc).1.toImage,
    (retained tab many (i:=5) (by omega) (by decide) (by decide) (by decide) sc).1.toImage,
    (retained tab many (i:=6) (by omega) (by decide) (by decide) (by decide) sc).1.toImage,
    keyAfter paid.id f,ma.1,bu.1,ma.2,bu.2,by omega,
    m.2.2.1,k.2.1,g.2.2.1,r.2.1,lookup.registration v f,
    fun _ g => lookup.root _ (compose f g),fun _ g => lookup.listed _ (compose f g),
    fun _ g => lookup.cap _ (compose f g)⟩

end Program.LaneStartAfter
