## Steps:

1. Create or join the room
2. Send user presence to the room
3. Wait for the `session-initiate` Jingle action
4. Convert Jingle to SDP, and offer to WebRTC
5. Ask for an answer to WebRTC
6. Convert the SDP to Jingle
7. Send to the room as `session-accept` Jingle action

## Preparation:

### Connect:

The first step, is to connect to the XMPP server used for Jitsi communication. In this code, we are using the Prosody server, with anonymous access

### Create the Room:

1. Request a new room to Jicofo focus system:

```xml
<iq from="ko5cxtlruwrsndfe@meet.jitsi/E47207ED-0F61-4FE5-8523-09A0F8903A9B" id="65436FA0-EE45-4B6C-801C-F9A8AABB0B60" to="focus.meet.jitsi" type="set">
	<conference room="TestName@muc.meet.jitsi" xmlns="http://jitsi.org/protocol/focus">
		<content name="audio">
			<channel endpoint="TestName@muc.meet.jitsi" initiator="true"/>
		</content>
		<content name="video">
			<channel endpoint="TestName@muc.meet.jitsi" initiator="true" last-n="2"/>
		</content>
	</conference>
</iq>
```

This example creates a room named "TestName" with 2 channels: video & audio.

The IQ is sent to the focus domain "focus.meet.jitsi", and the room information uses the public muc domain: "muc.meet.jitsi"

If the request is succesful, the server will reply with the recently created room information:

```xml
<iq from="focus.meet.jitsi" id="65436FA0-EE45-4B6C-801C-F9A8AABB0B60" to="ko5cxtlruwrsndfe@meet.jitsi/E47207ED-0F61-4FE5-8523-09A0F8903A9B" type="result" xmlns="jabber:client">
	<conference focusjid="focus@auth.meet.jitsi" ready="true" room="testname@muc.meet.jitsi" xmlns="http://jitsi.org/protocol/focus">
		<property name="authentication" value="false"/>
		<property name="sipGatewayEnabled" value="true"/>
	</conference>
</iq>
```

This response will tell if there is any authentication necessary when joining the room, and the room full JID

2. Join the recently created room, using the response data:

```xml
<presence to="testname@muc.meet.jitsi/BBB99F57">
	<x xmlns="http://jabber.org/protocol/muc"/>
</presence>
```

All users will join the room using a nickname that is the resource of the presence element.

### Join the Room:

1. If the conference was started by another user, all that is necessary is to join the room:

```xml
<presence to="testname@muc.meet.jitsi/BBB99F57">
	<x xmlns="http://jabber.org/protocol/muc"/>
</presence>
```

## First steps:

When connected to the room, the Jicofo server will start to forward the presence elements, similarly to:

```xml
<presence from="testname@muc.meet.jitsi/015ce964" to="scc-ruxpsywry9ra@meet.jitsi/71F245B8-347F-43CC-B7F9-9C1A0CDB334E" xmlns="jabber:client">
	<c hash="sha-1" node="http://jitsi.org/jitsimeet" ver="12a0JlElgsvtkqcjvfNtayNtIdw=" xmlns="http://jabber.org/protocol/caps"/>
	<avatar-id>119f941c2b2718f3e72c5c9c707dc057</avatar-id>
	<nick xmlns="http://jabber.org/protocol/nick">Test user</nick>
	<audiomuted xmlns="http://jitsi.org/jitmeet/audio">false</audiomuted>
	<videoType xmlns="http://jitsi.org/jitmeet/video">camera</videoType>
	<videomuted xmlns="http://jitsi.org/jitmeet/video">false</videomuted>
	<x xmlns="http://jabber.org/protocol/muc#user">
		<item affiliation="none" jid="zzy7eqfoiblkfryc@meet.jitsi/Cjxj5XOY" role="participant"/>
	</x>
</presence>
```

This elements have the informations about the other users in the room. This, also, indicates when an user joins or leaves the room. More informations for the UI can be fetched from this element:

- avatar-id: Gravatar id of the image used as user image
- nick: The display name of the user
- audiomuted: Flag to indicate if the user has the audio muted or not
- videomuted: Flag to indicate if the user has the video on or not
- videoType: Indication of the source of the video stream. For the apps, this will always be "camera".

The app can also send this presence object, to update the other participants.

## Jingle:

If the user is the only one in the room, the Jicofo server will forward presence elements, but no SDP/channel information will be provided. When a secondary user joins the room, all participants will receive an offer, in the form of a Jingle `session-initiate` action. The full XML can be seem in the docs, under [doc/jingle_session_init.xml](doc/jingle_session_init.xml).

Following Jingle protocol, an acklowdge is sent to the room:

```xml
<iq type="result" to="testname@muc.meet.jitsi/focus" id="c2NjLXJ1eHBzeXdyeTlyYUBtZWV0LmppdHNpLzcxRjI0NUI4LTM0N0YtNDNDQy1CN0Y5LTlDMUEwQ0RCMzM0RQB1bmVnVC0xNTAAsFz0Odm5vShhmJAVF7znww=="/>
```

At the same time, the app should:

1. Convert Jingle XML's to SDP
2. Set this SDP as remote description on the WebRTC peer connection (optional: Get the candidates, and add to the peer connection)
3. Request an answer from the WebRTC peer connection
4. Convert the SDP answer to Jingle XML
5. Send the Jingle as a `session-accept` action

## Resources:

* [XEP-0166: Jingle](https://xmpp.org/extensions/xep-0166.html)
* [XEP-0340: COnferences with LIghtweight BRIdging (COLIBRI)](https://xmpp.org/extensions/xep-0340.html)
* [Jitsi Jicofo](https://github.com/jitsi/jicofo)
* [Jitsi Docker image](https://github.com/FutureWorkshops/docker-jitsi-meet)