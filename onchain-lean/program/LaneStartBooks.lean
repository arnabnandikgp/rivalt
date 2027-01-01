import LaneStartLayout

namespace Program.LaneStartBooks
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

open LaneStartWire (Find publications bookSeeds)
open LaneStartSearch (bookResult priceResult)
open LaneStartFrame (Changes)
open LaneStartLayout (address)
open MakerDynamic (data)
variable {find : Find}

structure Search (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (find : Find) : Prop where
  books : bookResult w (reg p xs) (position p xs) =
    find (key (row s p xs 3) 110) (bookSeeds (row s p xs 3) (row s p xs 7))
  prices : ∀ z, Frame w z 96 → priceResult z (reg p xs) (book p xs) =
    find (key (row s p xs 3) 110) (MakerInitRule.priceSeeds (row s p xs 11))

def Bound (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (find : Find) :=
  publications find (row s p xs 3) (row s p xs 5) (row s p xs 7)
    (row s p xs 11) (row s p xs 12) = true

variable (tab : Table s p xs len) (before : Scope s v p xs) (fr : Changes v w p xs [6])
include tab many before fr

theorem unchanged (hi : i < xs.length) (np : i ≠ 1) (ip : i ≠ 7) (il : i ≠ 8) (nb : i ≠ 6) :
    LaneStartPublished.Image w (accPtr p xs i) (row s p xs i) := by
  have a := (retained tab many hi np ip il before).1
  have fit := MakerInitRead.fit tab hi
  have header := LaneStartFrame.header tab before.stack fr (by simp;omega) hi
  have off : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have fixed : BankFundMeta.Fixed v w (accPtr p xs i) :=
    ⟨fit,fr.level,fun j lo _ => header j lo (by omega),fun j _ _ => header j (by omega) (by omega)⟩
  have wr := LaneStartAfter.writable tab many hi np ip il before
  have pos : (accPtr p xs i+ABI.accIsExecutableOffset).toNat = (accPtr p xs i).toNat+3 :=
    u64_add_ofNat_toNat_noWrap (k:=3) (by omega)
  have base := Nat.le_trans fr.level (Nat.le_trans before.stack (Nat.le_trans tab.below
    (BankTable.bound tab hi).base))
  refine ⟨⟨BankFundMeta.info fixed a.info,Nat.le_trans fr.level a.above,?_,a.fit⟩,
    (BankFundMeta.bit fixed 2 (by decide)) ▸ wr.2,
    (BankFundMeta.bit fixed 3 (by decide)) ▸ a.executable,
    Nat.le_trans fr.level wr.1,by omega⟩
  apply BankFundMeta.keep a.bytes
  intro q lo high
  apply fr.keep q (Nat.le_trans a.above lo)
  intro k incl
  have eq : k = 6 := by simpa using incl
  subst k
  unfold LaneStartFrame.span inSpanNat
  by_cases lt : i < 6
  · have bound := (BankTable.bound tab hi).limit
    have le := BankRegion.order tab (i:=i+1) (j:=6) (by omega) (by omega)
    have off := (BankTable.bound tab (i:=6) (by omega)).data
    rw [row,BankTable.size] at high
    unfold data at high ⊢
    omega
  · have sep := BankSetupSpace.separate tab (i:=6) (by omega) hi (LaneStartFrame.small 6)
    unfold GovernRoute.data at sep
    unfold data at lo ⊢
    omega

theorem checked (rs : (row s p xs 3).data.length = 215) (room : 176 ≤ w.stackSp.toNat)
    (lookup : Search s w p xs find) :
    Spec w (LaneStartRoute.check p xs w) 176 (Bound s p xs find) := by
  have reg := unchanged many tab before fr (i:=3) (by omega) (by decide) (by decide) (by decide) (by decide)
  have bo := unchanged many tab before fr (i:=11) (by omega) (by decide) (by decide) (by decide) (by decide)
  have pr := unchanged many tab before fr (i:=12) (by omega) (by decide) (by decide) (by decide) (by decide)
  have mark := LaneStartLayout.carried tab many (i:=5) (by omega) before fr (by simp;omega)
  have pos := LaneStartLayout.carried tab many (i:=7) (by omega) before fr (by simp;omega)
  exact LaneStartPublication.checked (market:=row s p xs 5) (pos:=row s p xs 7)
    reg.header bo pr ⟨mark.above,mark.image⟩ ⟨pos.above,pos.image⟩ rs room lookup.books lookup.prices

end Program.LaneStartBooks
