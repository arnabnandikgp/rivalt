import MarketReservesPlan
import JournalOpenRights

namespace Program.MarketReservesLink
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {k : Bumps}
open MarketReservesRule (insurance vault mid parents vaultSeeds authSeeds result)
open MarketReservesPlan (Found)
open JournalOpenRule (Fixed)

/-- The search and explicit-bump services agree for the two addresses
reused by the insurance journal. The initializer only calls search. -/
abbrev Consistent (rt : StartRule.Runtime) (b : Bundle) :=
  ∀ seeds, seeds = vaultSeeds b ∨ seeds = authSeeds b →
    ∀ name bump, rt.find seeds = some (name,bump) →
      rt.env.derive (seeds ++ [[bump]]) = some name

def journal (o : Bundle) (dst : Row) : Fixed :=
  ⟨o.g,o.cfg,o.domain,o.market,o.ins,dst,o.sys⟩

theorem readKey {left : Bytes} {n : Nat} (size : left.length = n) (addr : Key) (right : Bytes) :
    BitVec.ofNat 256 (Wire.read (left ++ asBytes addr ++ right) n 32) = addr := by
  have len : (asBytes addr).length = 32 := width ..
  rw [Wire.read,List.append_assoc,List.drop_left' size,List.take_left' len,
    asBytes,roundTrip _ _ addr.isLt,BitVec.ofNat_toNat]
  simp

theorem recorded (b : Bundle) (k : Bumps) :
    BitVec.ofNat 256 (Wire.read (insurance b k) 10 32) = b.market.raw.account.key ∧
    BitVec.ofNat 256 (Wire.read (insurance b k) 42 32) = b.vault.raw.account.key := by
  unfold insurance
  rw [List.append_assoc _ (Creation.zeros 8),List.append_assoc _ [k.vault,k.auth]]
  constructor
  · rw [List.append_assoc _ (asBytes b.vault.raw.account.key)]
    exact readKey rfl _ _
  · exact readKey (by simp [asBytes,width]) _ _

theorem bumps (b : Bundle) (k : Bumps) :
    UInt8.ofNat (Wire.read (insurance b k) 74 1) = k.vault ∧
    UInt8.ofNat (Wire.read (insurance b k) 75 1) = k.auth := by
  have seg : (insurance b k).drop 74 = [k.vault,k.auth] ++ (Creation.zeros 8 ++ encode 8 1) := by
    rw [insurance,List.append_assoc _ (Creation.zeros 8),List.append_assoc _ [k.vault,k.auth],
      List.drop_left' (by simp [asBytes,width])]
  have tail : (insurance b k).drop 75 = [k.auth] ++ (Creation.zeros 8 ++ encode 8 1) := by
    rw [show 75 = 74+1 by rfl,← List.drop_drop,seg]
    rfl
  unfold Wire.read
  rw [seg,tail]
  simp [decode]

theorem token (b : Bundle) :
    BitVec.ofNat 256 (Wire.read (vault b) 0 32) = b.mint.raw.account.key ∧
    BitVec.ofNat 256 (Wire.read (vault b) 32 32) = b.auth.raw.account.key := by
  unfold vault CreateDomainHost.physical
  rw [List.append_assoc _ [1],List.append_assoc _ (Creation.zeros 44)]
  constructor
  · exact readKey (left:=[]) rfl _ _
  · exact readKey (width ..) _ _

theorem reserve (ok : parents rt b) (found : Found rt b k) (service : Consistent rt b) (dst : Row) :
    JournalOpenRights.Reserve rt (journal (result rt b k) dst)
      b.vault.raw.account.key b.mint.raw.account.key b.auth.raw.account.key := by
  refine ⟨(recorded b k).2,ok.2.2.2.2.2.2.2.2,?_,?_⟩
  · change rt.env.derive [Creation.seed "ins_vault",mid b,asBytes b.mint.raw.account.key,
      [UInt8.ofNat (Wire.read (insurance b k) 74 1)]] = _
    rw [(bumps b k).1]
    exact service _ (.inl rfl) _ _ found.1
  · change rt.env.derive [Creation.seed "ins_auth",mid b,
      [UInt8.ofNat (Wire.read (insurance b k) 75 1)]] = _
    rw [(bumps b k).2]
    exact service _ (.inr rfl) _ _ found.2.2.2.2

end Program.MarketReservesLink
