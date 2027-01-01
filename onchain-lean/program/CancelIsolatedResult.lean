import CancelIsolatedSelection

namespace Program.CancelIsolatedResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelGateResult (Ready)
open CancelGateInput (rows)
open GovernInput (Image Frame)
open CancelIsolatedIndex (cursor rest)
open CancelIsolatedBank (Hit target position load Service)
open CancelIsolatedSelection (Chosen Tail)
open AccountView (dataPtr)
variable {s t u : SvmState} {p len height i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat} {keys : Nat → Key}

def ptr (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) := dataPtr (cursor p xs i)
def slot (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) := ptr p xs i+53

/-- A decoded position and its complete core stayed in input memory
across the 112-byte address search. No financial or tick update here. -/
structure Loaded (u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (e : Governance.Env) (ma ip rec listing : Raw) : Prop where
  bound : i.toNat < 64
  advance : Input.skipAccounts (accPtr p xs 7) i u = .ok (cursor p xs i) u
  view : Image u (cursor p xs i) ip
  header : PlacementTable.Header ip e.runtime.clearing
  linked : PlaceIsolated.Bound ma.account.key ip rec listing
  name : (e.derive (CancelIsolatedCheck.seeds ma ip listing)).map Prod.fst = some (key rec 10)
  subaccount : (u.readU16 (ptr p xs i+42)).toNat = read ip.data 42 2
  core : BytesAt u (slot p xs i) ((ip.data.drop 53).take 96)
  cash : loadU64 (ptr p xs i) 45 u = .ok (word ip 45) u
  fraction : loadU64 (ptr p xs i) 149 u = .ok (word ip 149) u
  reserved : loadU64 (slot p xs i) 84 u = .ok (word ip 137) u
  orders : (u.readU32 (slot p xs i+92)).toNat = read ip.data 145 4

variable (h : CancelGateRaw.Runtime s p xs len e) (ready : Ready s p xs len height e packed)
    (fr : Frame s t used) (room : 112 ≤ t.stackSp.toNat) (svc : Service s t p len xs e)
    (ok : load p len xs t = .ok i u)
include h ready fr room svc ok

theorem readback :
    let y := rows s p xs
    let ip := position s p xs i
    Frame t u 112 ∧ Hit s p xs i ∧ Loaded u p xs i e y.ma ip y.exec y.market := by
  obtain ⟨_,hit,valid,after⟩ := CancelIsolatedBank.loaded h ready fr room svc ok
  have both := GovernInput.compose fr after
  have im := LaneEndWitnessHeader.account h.bank both hit.1 hit.2.1
  have flag := (BankSlot.setup h.bank.wire h.bank.low (BankTable.member hit.1) hit.2.1).1.flag
  have high := both.level
  let ip := position s p xs i
  have data : BytesAt u (ptr p xs i) ip.data := im.image.bytes
  obtain ⟨⟨w,⟨owner,size,tag⟩,passive⟩,⟨version,openIp,margin,market⟩,name,orders⟩ := valid
  change ip.data.length = 157 at size
  have same : key (rows s p xs).exec 10 = ip.account.key := hit.2.2.1.symm
  have view : Image u (cursor p xs i) ip := by
    refine ⟨im.image.info,im.image.above,data,?_,Nat.le_trans (by omega) flag,passive⟩
    rw [← bne_iff_ne]
    exact Bool.eq_iff_iff.mp im.writable
  have bound := hit.1
  have cap := ready.2.2.2.1
  refine ⟨after,hit,by omega,CancelIsolatedBank.skip h both hit,view,
    ⟨w,owner,passive,size,tag,version⟩,⟨same,margin,version,openIp,market,orders⟩,
    name.trans (congrArg some same.symm),OwnerRead.read16 data 42 (by omega),
    FundChunk.part data 53 96 (by omega),?_,?_,?_,?_⟩
  · have eq : u.readU64 (ptr p xs i+45) = word ip 45 := OwnerRead.wordAt data 45 (by omega)
    rw [← eq];rfl
  · have eq : u.readU64 (ptr p xs i+149) = word ip 149 := OwnerRead.wordAt data 149 (by omega)
    rw [← eq];rfl
  · have eq : u.readU64 (slot p xs i+84) = word ip 137 := by
      rw [slot,UInt64.add_assoc]
      exact OwnerRead.wordAt data 137 (by omega)
    rw [← eq];rfl
  · rw [slot,UInt64.add_assoc]
    exact read32 data 145 (by omega)

theorem mark (tail : Tail xs keys) {prior : List Key} {bits : Ptr}
    (seen : CollectMask.Tracked bits (rest s p xs) prior) :
    CollectMask.Tracked (bits ||| (1 <<< i)) (rest s p xs) (target s p xs :: prior) :=
  CancelIsolatedSelection.tracked tail ready
    ((CancelIsolatedSelection.accepted tail ready h fr room svc).mp ⟨u,ok⟩) seen

end Program.CancelIsolatedResult
