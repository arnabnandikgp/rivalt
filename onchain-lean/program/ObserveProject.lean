import ObserveFeed
import ObserveRiskWrite

namespace Program.ObserveProject
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! Publication overwrites bytes 79 through 166 and terms overwrite
169 through 180. The cap at 167 and the funding deadline are preserved. -/

theorem adjacent (xs a b : Bytes) (i j : Nat) (atEnd : i+a.length = j) (room : j ≤ xs.length) :
    Wire.put (Wire.put xs i a) j b = Wire.put xs i (a ++ b) := by
  subst j
  have front : (xs.take i ++ a).length = i+a.length := by
    rw [List.length_append,List.length_take];omega
  rw [Wire.put,Wire.put,List.take_left' front,← List.drop_drop,List.drop_left' front,List.drop_drop,
    Wire.put,List.length_append,Nat.add_assoc]
  simp only [List.append_assoc]

theorem outside {xs : Bytes} (v : Bytes) (i j n : Nat) (fit : i+v.length ≤ xs.length)
    (sep : j+n ≤ i ∨ i+v.length ≤ j) :
    ((Wire.put xs i v).drop j).take n = (xs.drop j).take n := by
  have h := overwrite xs v i fit
  rcases sep with hi | hi
  · have cut (ys : Bytes) : (ys.drop j).take n = ((ys.take i).drop j).take n := by
      simp [List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ i-j)]
    rw [cut,h.2.1,← cut]
  · obtain ⟨k,rfl⟩ := Nat.exists_eq_add_of_le hi
    rw [← List.drop_drop,h.2.2.2,List.drop_drop]

def first (f : Raw) := asBytes f.account.key ++ Governance.field f 46 8 ++ Governance.field f 86 16
def publication (f : Raw) := first f ++ Governance.field f 54 32
def terms (m st : Raw) := Governance.field st 42 8 ++ Governance.field m 79 4

theorem lengths {m st f : Raw} (ms : m.data.length = 83) (ss : st.data.length = 51)
    (fs : f.data.length = 102) :
    (first f).length = 56 ∧ (publication f).length = 88 ∧ (terms m st).length = 12 := by
  simp [first,publication,terms,asBytes,width,Governance.field,ms,ss,fs]

theorem project {m st f a : Raw} (ms : m.data.length = 83) (ss : st.data.length = 51)
    (fs : f.data.length = 102) (sz : a.data.length = 243) (seq : UInt64) :
    Wire.put (Wire.put (write64 a.data 230 seq) 79 (publication f)) 169 (terms m st) =
      (Observation.projected a m st f seq).data := by
  obtain ⟨_,lp,lt⟩ := lengths ms ss fs
  have size := (overwrite a.data (publication f) 79 (by omega)).1
  rw [write64,← OwnerDual.reversePut _ _ _ 79 230 (by omega) (by rw [width];omega),
    ← OwnerDual.reversePut _ _ _ 169 230 (by omega) (by rw [width];omega)]
  rfl

def save (mp sp ap feed : Ptr) : SolanaM Unit := do
  let f := AccountView.dataPtr feed
  memcpy (ap+79) (AccountView.keyPtr feed) 32
  storeU64 ap 111 (← loadU64 f 46)
  memcpy (ap+119) (f+86) 16
  memcpy (ap+135) (f+54) 32
  storeU64 ap 169 (← loadU64 sp 42)
  storeU32 ap 177 (← loadU32 mp 79)

end Program.ObserveProject
