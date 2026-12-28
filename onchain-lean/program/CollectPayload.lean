import CollectLogFields
import CollectLogLevel

namespace Program.CollectPayload
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio CollectLogFields

/-! Compare the bytes with the reference event, including the updated
sequence and both 128-bit pool totals. -/
theorem two (data : Bytes) (h : 80 ≤ data.length) :
    (data.drop 48).take 32 =
    encode 16 (Wire.read data 48 16) ++ encode 16 (Wire.read data 64 16) := by
  rw [← (field data 48 16 (by omega)).2,← (field data 64 16 (by omega)).2]
  exact (List.take_add (l := data.drop 48) (i := 16) (j := 16)).trans
    (by rw [List.drop_drop])

theorem limb {n value : Nat} {v : Int} (eq : (value : Int) = v) (small : value < 256^n) :
    encode n value = Cross.enc n v := by
  have bound := Int.ofNat_lt.mpr small
  rw [Int.natCast_pow] at bound
  have hi : (value : Int) < 256^n := bound
  rw [Cross.enc,← eq,Int.emod_eq_of_lt (Int.natCast_nonneg _) hi,Int.toNat_natCast]

theorem agrees (m : Raw) (i : Nat) (x : Row) (y : Collection) (domain k : Key)
    (ys zs : Bytes) (atoms seq : Ptr)
    (room : 154+96*i+76 ≤ m.data.length) (pool : 88 ≤ ys.length) (row : 80 ≤ zs.length)
    (market : x.market = RiskWire.marketAt m i) (leg : x.leg = RiskWire.readLeg m i)
    (key : Wire.read ys 10 32 = domain.toNat) (counter : Wire.read ys 80 8 = seq.toNat)
    (charge : (atoms.toNat : Int) = y.atoms)
    (check : Wire.read zs 0 16 = (y.position.checkpoint % 2^128).toNat)
    (due : (Wire.read zs 48 16 : Int) = y.pool)
    (dust : (Wire.read zs 64 16 : Int) = y.dust) :
    payload (m.data.drop (154+96*i)) ys zs k atoms =
      Cross.collectionLog domain k x y seq (Wire.read ys 48 16) (Wire.read ys 64 16) := by
  obtain ⟨mid,size,parts,prior⟩ := CollectLogFields.slot m i room
  have head := (field zs 0 16 (by omega)).2
  rw [List.drop_zero,check] at head
  have cap : atoms.toNat < 256^8 := atoms.toNat_lt
  rw [payload,Cross.collectionLog,(field ys 10 32 (by omega)).2,key,mid,
    (field ys 80 8 (by omega)).2,counter,limb charge cap,size,parts,prior,head,
    two zs row,two ys (by omega),limb due (field zs 48 16 (by omega)).1,
    limb dust (field zs 64 16 (by omega)).1,market,leg]
  have tagEq : encode 8 tag.toNat ++ [7] = [176,77,24,187,13,42,218,229,7] := by decide
  rw [tagEq]
  simp only [List.append_assoc]
  rfl

end Program.CollectPayload
