import CancelSealSigned

namespace Program.CancelSealSignal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
variable {s w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
open CancelEntryIsolated (expired)
open CancelIsolatedPath (prior)
open CancelClockLookup (number)
variable {z post : SvmState} {ctx : Ptr}
open CancelClockLookup (order)
open IndividualRead (terms)
open CancelFinishInput (row)
open CancelFinishRelease (rev)
variable {used : List Key} {a : Ptr} {layout : Raw}
open CancelRenewPosted (Posted)
variable {d y : SvmState} {g : Nat} {k : Key} {raw : Raw}
open TickRecord (update)
open CancelRenewSequence (Bumped)
variable {ma : Raw}
open CancelFinishAmount (left)
variable {id revision total : Ptr} {expiredFlag : Bool}
open CancelSealOrder (Output WrittenOrder)
open CancelSealPage (data)
open CancelSealArrival (Movement)
variable {j : Ptr}

def event (order : Raw) (id revision total : Ptr) (expiredFlag packed : Bool) :=
  if packed then CancelPagePostResult.event order id revision total expiredFlag
  else RestingPayload.payload (CancelFinal.after order revision expiredFlag false).data
    (terms order) total

def finalLog (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  event (rows s p xs).order (number s p len xs packed) (rev s p len xs)
    (left (position s p xs i) (row s p len xs packed)) (expired s p len xs e packed) packed

def events (s : SvmState) (p len i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (g : Nat) :=
  [CancelArrivalFrame.payload (position s p xs i) (rows s p xs).exec (rows s p xs).layout g,
    finalLog s p len i xs e packed]

theorem signal (order : WrittenOrder y post a raw id revision total expiredFlag packed) :
    traceOf post = traceOf (OwnerTriple.logged y [event raw id revision total expiredFlag packed]) := by
  cases packed
  · exact order.receipt.trace
  · exact order.trace

theorem kept (order : WrittenOrder y post a raw id revision total expiredFlag packed)
    (im : BytesAt y a raw.data) (size : raw.data.length = if packed then 6349 else 390)
    (ge : y.stackSp.toNat ≤ j.toNat) (free : ¬inSpanNat a raw.data.length j) :
    post.mem j = y.mem j := by
  cases packed
  · exact order.receipt.kept j ge (by rw [← show raw.data.length = 390 from size];exact free)
  · have len : raw.data.length = 6349 := size
    have fit := im.fits
    rw [len] at free fit
    have pos : (a+107).toNat = a.toNat+107 := u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
    have off := CancelPagePostStore.pos fit id
    have small := CancelPickRule.small id
    unfold PackedRule.offset at off
    unfold inSpanNat at free
    exact CancelPagePostRead.kept order j ge (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega)

theorem trace (h : Posted s w p len ctx i xs e packed used)
    (quiet : traceOf w = traceOf s)
    (move : Movement s w d z p len ctx i xs e packed used g)
    (bump : Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
      (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g)
    (out : Output s y post p len i xs e packed) :
    traceOf post = traceOf (OwnerTriple.logged s (events s p len i xs e packed g)) := by
  have prior := h.edit.update.quiet.trans quiet
  have step := bump.effect.trace.trans (move.effect.trace.trans (OwnerEmit.loggedTrace _ prior))
  refine (signal out).trans ((OwnerEmit.loggedTrace _ step).trans ?_)
  simp only [events,finalLog,OwnerTriple.logged,List.map_cons,List.map_nil,List.append_assoc,
    List.cons_append,List.nil_append]

end Program.CancelSealSignal
