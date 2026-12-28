import BankRevision

namespace Program.BankMarketFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

theorem statusBytes (u : Raw) (size : u.data.length = 51) (v : UInt8) (n : UInt64) :
    let out := GovernEdit.changed u v n
    word out 42 = n ∧ byte out 50 = v ∧ out.data.take 42 = u.data.take 42 := by
  let bytes := encode 8 n.toNat ++ [v]
  have wide : bytes.length = 9 := by simp [bytes,width]
  have wrote := overwrite u.data bytes 42 (by omega)
  let after := put u.data 42 bytes
  have tail : after.drop 42 = bytes := by
    have h := wrote.2.2.1
    rw [List.take_of_length_le (by simp only [List.length_drop,wrote.1];omega)] at h
    exact h
  have first : bytes.take 8 = encode 8 n.toNat := by
    simpa only [width] using List.take_left (l₁ := encode 8 n.toNat) (l₂ := [v])
  have last : after.drop 50 = [v] := by
    rw [show 50 = 42+8 from rfl,← List.drop_drop,tail]
    simpa only [width] using List.drop_left (l₁ := encode 8 n.toNat) (l₂ := [v])
  refine ⟨?_,?_,wrote.2.1⟩
  · change UInt64.ofNat (read after 42 8) = _
    rw [Wire.read,tail,first,roundTrip _ _ n.toNat_lt,UInt64.ofNat_toNat]
  · change UInt8.ofNat (read after 50 1) = _
    simp [Wire.read,last,decode]

theorem configBytes (m u : Raw) (ms : m.data.length = 83) (us : u.data.length = 51)
    (ix : Bytes) (n : UInt64) :
    let out := GovernEdit.configured m u ix n
    word out.2 42 = n ∧ byte out.2 50 = byte u 50 ∧ out.2.data.take 42 = u.data.take 42 ∧
    out.1.data.take 47 = m.data.take 47 ∧ out.1.data.drop 47 = GovernEdit.config ix := by
  have wide : (GovernEdit.config ix).length = 36 := by simp [GovernEdit.config,asBytes,width]
  have wrote := overwrite m.data (GovernEdit.config ix) 47 (by omega)
  have changed := overwrite u.data (encode 8 n.toNat) 42 (by rw [width];omega)
  refine ⟨?_,?_,changed.2.1,wrote.2.1,?_⟩
  · simp only [GovernEdit.configured,word,read_write64 u.data 42 n (by omega),UInt64.ofNat_toNat]
  · simp only [GovernEdit.configured,byte,disjoint64 u.data 42 n (by omega) 50 1 (by decide)]
  · have h := wrote.2.2.1
    rw [List.take_of_length_le (by simp only [List.length_drop,wrote.1];omega)] at h
    exact h

end Program.BankMarketFields
